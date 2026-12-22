/* Trịnh Quang Huy | Bình luận lồng nhau, đồng bộ số lượng và chống spam.
   Chạy trên ForumHQT sau khi khởi tạo bộ bảng chung. Không tạo lại bảng hay nạp lại dữ liệu. */
USE ForumHQT;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- Tra cứu theo tác giả và thời gian, không quét toàn bộ diễn đàn mỗi lần gửi.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.comments') AND name = N'IX_comments_user_created')
    CREATE INDEX IX_comments_user_created ON dbo.comments(user_id, created_at DESC) INCLUDE (post_id, parent_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.audit_logs') AND name = N'IX_audit_comment_submissions')
    CREATE INDEX IX_audit_comment_submissions ON dbo.audit_logs(user_id, action, created_at DESC);
GO

-- 1. LEFT JOIN để bình luận gốc vẫn xuất hiện dù không có bình luận cha.
CREATE OR ALTER VIEW dbo.vw_comment_details
AS
SELECT c.id AS comment_id, c.post_id, p.title AS post_title, p.status AS post_status,
       c.user_id, u.name AS author_name, c.content,
       c.parent_id, parent.content AS parent_content, pu.name AS parent_author_name,
       c.created_at, c.updated_at
FROM dbo.comments AS c
JOIN dbo.posts AS p ON p.id = c.post_id
JOIN dbo.users AS u ON u.id = c.user_id
LEFT JOIN dbo.comments AS parent ON parent.id = c.parent_id
LEFT JOIN dbo.users AS pu ON pu.id = parent.user_id;
GO

-- 2. Mọi cấp trả lời đều có post_id. Không cần duyệt cây để đếm cả bài.
CREATE OR ALTER FUNCTION dbo.fn_count_post_comments(@post_id INT)
RETURNS INT
AS
BEGIN
    DECLARE @total INT;
    SELECT @total = COUNT(*) FROM dbo.comments WHERE post_id = @post_id;
    RETURN @total;
END;
GO

-- 3. @comment_id OUTPUT dùng làm @parent_id cho lần trả lời tiếp theo.
CREATE OR ALTER PROCEDURE dbo.sp_add_comment
    @post_id INT,
    @user_id INT,
    @content NVARCHAR(MAX),
    @parent_id INT = NULL,
    @comment_id INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @comment_id = NULL;
    DECLARE @outer_tran INT = @@TRANCOUNT, @status NVARCHAR(20);

    -- Kiểm tra trước khi chuyển sang NVARCHAR(2000) để không cắt âm thầm nội dung dài.
    DECLARE @spaces NVARCHAR(5) = N' ' + NCHAR(9) + NCHAR(10) + NCHAR(13) + NCHAR(160);
    SET @content = TRIM(@spaces FROM @content);
    IF @content IS NULL OR LEN(@content) < 2 OR DATALENGTH(@content) > 4000
        THROW 51305, N'Bình luận phải có từ 2 đến 2000 ký tự.', 1;

    BEGIN TRY
        IF @outer_tran = 0 BEGIN TRANSACTION;
        ELSE SAVE TRANSACTION add_comment;

        -- Một tài khoản có thể gửi từ hai bài khác nhau. Giữ khóa cho đến khi trigger kiểm tra xong.
        IF NOT EXISTS (SELECT 1 FROM dbo.users WITH (UPDLOCK, HOLDLOCK) WHERE id = @user_id AND is_active = 1)
            THROW 51303, N'Tài khoản không tồn tại hoặc đã bị vô hiệu hóa.', 1;
        SELECT @status = status FROM dbo.posts WITH (UPDLOCK, HOLDLOCK) WHERE id = @post_id;
        IF @status IS NULL
            THROW 51301, N'Bài viết không tồn tại.', 1;
        IF @status <> N'active'
            THROW 51302, N'Bài viết đã khóa hoặc bị ẩn, không thể bình luận.', 1;
        IF @parent_id IS NOT NULL AND NOT EXISTS (
            SELECT 1 FROM dbo.comments WITH (UPDLOCK, HOLDLOCK) WHERE id = @parent_id AND post_id = @post_id
        )
            THROW 51304, N'Bình luận cha không tồn tại hoặc thuộc bài viết khác.', 1;

        INSERT INTO dbo.comments (post_id, user_id, parent_id, content)
        VALUES (@post_id, @user_id, @parent_id, @content);
        SET @comment_id = CONVERT(INT, SCOPE_IDENTITY());
        IF @outer_tran = 0 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @outer_tran = 0 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        ELSE IF XACT_STATE() = 1 ROLLBACK TRANSACTION add_comment;
        THROW;
    END CATCH;
END;
GO

-- 4. Kiểm tra cả khi ghi trực tiếp, không qua thủ tục. Một dòng sai hủy cả lệnh.
CREATE OR ALTER TRIGGER dbo.trg_comments_validate_and_sync
ON dbo.comments
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1 FROM inserted AS i
        JOIN dbo.posts AS p WITH (UPDLOCK, HOLDLOCK) ON p.id = i.post_id
        WHERE p.status <> N'active'
    )
        THROW 51302, N'Bài viết đã khóa hoặc bị ẩn, không thể bình luận.', 1;

    -- Kiểm tra cả hai chiều khi đổi bài: không tách cha khỏi các con đang có.
    IF EXISTS (
        SELECT 1 FROM inserted AS i
        JOIN dbo.comments AS parent ON parent.id = i.parent_id
        WHERE parent.post_id <> i.post_id
    ) OR EXISTS (
        SELECT 1 FROM inserted AS i
        JOIN deleted AS d ON d.id = i.id AND d.post_id <> i.post_id
        JOIN dbo.comments AS child ON child.parent_id = i.id
        WHERE child.post_id <> i.post_id
    )
        THROW 51304, N'Bình luận cha và câu trả lời phải thuộc cùng một bài viết.', 1;

    -- Một lần đổi cha không được biến chính nó hoặc một hậu duệ thành tổ tiên.
    IF UPDATE(parent_id) AND EXISTS (SELECT 1 FROM inserted WHERE parent_id IS NOT NULL)
    BEGIN
        DECLARE @cycle BIT = 0;
        ;WITH ancestors AS (
            SELECT id AS start_id, parent_id FROM inserted WHERE parent_id IS NOT NULL
            UNION ALL
            SELECT a.start_id, c.parent_id
            FROM ancestors AS a
            JOIN dbo.comments AS c ON c.id = a.parent_id
            WHERE a.start_id <> a.parent_id AND c.parent_id IS NOT NULL
        )
        SELECT TOP (1) @cycle = 1 FROM ancestors WHERE start_id = parent_id
        OPTION (MAXRECURSION 32767);
        IF @cycle = 1
            THROW 51306, N'Quan hệ trả lời không được tạo thành vòng lặp.', 1;
    END;

    -- Chỉ INSERT tiêu tốn lượt gửi. Tính chung bình luận gốc và trả lời trên mọi bài.
    IF EXISTS (SELECT id FROM inserted EXCEPT SELECT id FROM deleted)
    BEGIN
        DECLARE @batch TABLE (user_id INT PRIMARY KEY, additions INT NOT NULL);
        INSERT INTO @batch (user_id, additions)
        SELECT u.id, COUNT(*) FROM inserted AS i
        JOIN dbo.users AS u WITH (UPDLOCK, HOLDLOCK) ON u.id = i.user_id
        LEFT JOIN deleted AS d ON d.id = i.id
        WHERE d.id IS NULL GROUP BY u.id;
        IF EXISTS (SELECT 1 FROM @batch WHERE additions > 5)
            THROW 51309, N'Một lệnh không thể gửi quá 5 bình luận cho cùng một tài khoản.', 1;

        DECLARE @now DATETIME2(0) = SYSDATETIME(), @duplicate INT = 0, @quota INT = 0;
        DECLARE @message NVARCHAR(200), @wait TINYINT;
        -- Cùng người, bài, cha (kể cả NULL) và nội dung phân biệt hoa thường.
        SELECT @duplicate = COALESCE(MAX(30 - DATEDIFF(SECOND, c.created_at, @now)), 0)
        FROM inserted AS i
        LEFT JOIN deleted AS d ON d.id = i.id
        JOIN dbo.comments AS c ON c.user_id = i.user_id AND c.post_id = i.post_id AND c.id <> i.id
            AND (c.parent_id = i.parent_id OR (c.parent_id IS NULL AND i.parent_id IS NULL))
            AND c.content COLLATE Latin1_General_100_BIN2 = i.content
        WHERE d.id IS NULL AND c.created_at > DATEADD(SECOND, -30, @now) AND c.created_at <= @now;

        -- Với n lượt mới, phải đợi lượt cũ thứ (6 - n) tính từ mới nhất hết hạn.
        -- Nhật ký lưu thời điểm gửi, không sao chép nội dung. Xóa bình luận không trả lại lượt.
        ;WITH recent AS (
            SELECT b.additions, a.created_at,
                   ROW_NUMBER() OVER (PARTITION BY b.user_id ORDER BY a.created_at DESC) AS position
            FROM @batch AS b JOIN dbo.audit_logs AS a ON a.user_id = b.user_id
            WHERE a.action = N'CREATE_COMMENT' AND a.created_at > DATEADD(SECOND, -60, @now)
                AND a.created_at <= @now
        )
        SELECT @quota = COALESCE(MAX(60 - DATEDIFF(SECOND, created_at, @now)), 0)
        FROM recent WHERE position = 6 - additions;

        -- Báo điều kiện phải chờ lâu hơn. ERROR_STATE mang số giây cho ứng dụng.
        IF @quota > 0 AND @quota >= @duplicate
        BEGIN
            SET @wait = @quota;
            SET @message = CONCAT(N'Giới hạn 5 bình luận trong 60 giây. Vui lòng đợi ', @wait, N' giây trước khi gửi lại.');
            THROW 51309, @message, @wait;
        END;
        IF @duplicate > 0
        BEGIN
            SET @wait = @duplicate;
            SET @message = CONCAT(N'Bạn vừa gửi nội dung này. Vui lòng đợi ', @wait, N' giây trước khi gửi lại.');
            THROW 51307, @message, @wait;
        END;

        INSERT INTO dbo.audit_logs (user_id, action, target_table, target_id, description, created_at)
        SELECT i.user_id, N'CREATE_COMMENT', N'comments', i.id, CONCAT(N'Bình luận trong bài #', i.post_id), @now
        FROM inserted AS i LEFT JOIN deleted AS d ON d.id = i.id WHERE d.id IS NULL;
    END;

    -- Đếm lại theo tập bài bị tác động, kể cả bài cũ khi chuyển và bài vừa hết bình luận.
    ;WITH affected AS (
        SELECT post_id FROM inserted
        UNION
        SELECT post_id FROM deleted
    )
    UPDATE p SET comment_count = t.total
    FROM dbo.posts AS p
    JOIN affected AS a ON a.post_id = p.id
    CROSS APPLY (SELECT COUNT(*) AS total FROM dbo.comments AS c WHERE c.post_id = p.id) AS t
    WHERE p.comment_count <> t.total;
END;
GO

-- 4b. Lưu nội dung cũ/mới theo từng dòng. Không mặc định người sửa là tác giả.
CREATE OR ALTER TRIGGER dbo.trg_comments_audit_update
ON dbo.comments
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(content) RETURN;

    INSERT INTO dbo.audit_logs (user_id, action, target_table, target_id, old_value, new_value, description)
    SELECT TRY_CONVERT(INT, SESSION_CONTEXT(N'actor_user_id')), N'UPDATE_COMMENT', N'comments', i.id,
           (SELECT d.user_id AS author_id, d.content AS content FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
           (SELECT i.user_id AS author_id, i.content AS content FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
           CONCAT(N'Sửa bình luận trong bài #', i.post_id)
    FROM inserted AS i
    JOIN deleted AS d ON d.id = i.id
    WHERE CONVERT(VARBINARY(MAX), i.content) <> CONVERT(VARBINARY(MAX), d.content);
END;
GO

-- 5. Xóa nguyên nhánh trong một giao dịch, không cần đổi FK NO ACTION thành CASCADE.
CREATE OR ALTER PROCEDURE dbo.sp_tx_delete_comment_tree
    @comment_id INT,
    @actor_user_id INT = NULL,
    @deleted_count INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET @deleted_count = 0;
    DECLARE @outer_tran INT = @@TRANCOUNT, @post_id INT, @old_value NVARCHAR(MAX);
    DECLARE @tree TABLE (id INT PRIMARY KEY);
    DECLARE @links TABLE (report_id INT, comment_id INT);

    BEGIN TRY
        IF @outer_tran = 0 BEGIN TRANSACTION;
        ELSE SAVE TRANSACTION delete_comment_tree;

        -- Cùng thứ tự với sp_add_comment: khóa bài trước, sau đó khóa và kiểm tra lại gốc.
        SELECT @post_id = post_id FROM dbo.comments WHERE id = @comment_id;
        IF NOT EXISTS (SELECT 1 FROM dbo.posts WITH (UPDLOCK, HOLDLOCK) WHERE id = @post_id)
           OR NOT EXISTS (SELECT 1 FROM dbo.comments WITH (UPDLOCK, HOLDLOCK)
                          WHERE id = @comment_id AND post_id = @post_id)
            THROW 51308, N'Bình luận cần xóa không tồn tại.', 1;
        IF @actor_user_id IS NOT NULL AND NOT EXISTS (
            SELECT 1 FROM dbo.users WHERE id = @actor_user_id AND is_active = 1
        )
            THROW 51303, N'Tài khoản thực hiện không hợp lệ.', 1;

        ;WITH comment_tree AS (
            SELECT @comment_id AS id
            UNION ALL
            SELECT c.id FROM dbo.comments AS c WITH (UPDLOCK, HOLDLOCK)
            JOIN comment_tree AS parent ON parent.id = c.parent_id
            WHERE c.post_id = @post_id
        )
        INSERT INTO @tree (id) SELECT id FROM comment_tree OPTION (MAXRECURSION 32767);

        -- Giữ báo cáo, liên kết về bài nếu trước đó chỉ có comment_id (CK_reports_target).
        -- Lưu quan hệ cũ trong nhật ký để có thể truy lại bình luận bị báo cáo.
        UPDATE r SET post_id = COALESCE(r.post_id, @post_id), comment_id = NULL, updated_at = SYSDATETIME()
        OUTPUT deleted.id, deleted.comment_id INTO @links (report_id, comment_id)
        FROM dbo.reports AS r JOIN @tree AS t ON t.id = r.comment_id;

        -- SQL Server kiểm tra FK tự tham chiếu sau cả câu DELETE, không xóa từng cấp.
        DELETE c FROM dbo.comments AS c JOIN @tree AS t ON t.id = c.id;
        SET @deleted_count = @@ROWCOUNT;

        SELECT @old_value = (
            SELECT @post_id AS post_id, @deleted_count AS deleted_count,
                   (SELECT report_id, comment_id FROM @links FOR JSON PATH) AS report_links
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );
        INSERT INTO dbo.audit_logs (user_id, action, target_table, target_id, old_value, description)
        VALUES (@actor_user_id, N'DELETE_COMMENT_TREE', N'comments', @comment_id, @old_value,
                CONCAT(N'Xóa nhánh gồm ', @deleted_count, N' bình luận trong bài #', @post_id));

        IF @outer_tran = 0 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @outer_tran = 0 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        ELSE IF XACT_STATE() = 1 ROLLBACK TRANSACTION delete_comment_tree;
        THROW;
    END CATCH;
END;
GO
