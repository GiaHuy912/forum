/* Vũ Huy Hoàng | Quản lý chuyên mục, xóa an toàn và gộp bài viết.
   Cài sau 01 và 03. Có thể chạy lại trên ForumHQT mà không nạp lại dữ liệu. */
USE ForumHQT;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Mỗi bài chỉ xuất hiện một lần dù có nhiều bình luận hoặc trả lời.
-- Nếu các bài cùng thời điểm, lấy bài có id lớn nhất làm bài mới nhất.
CREATE OR ALTER VIEW dbo.vw_category_statistics
AS
WITH comment_totals AS (
    SELECT post_id, COUNT_BIG(*) AS total
    FROM dbo.comments
    GROUP BY post_id
),
category_totals AS (
    SELECT p.category_id, COUNT(*) AS total_posts,
           SUM(ISNULL(cm.total, 0)) AS total_comments,
           SUM(CASE WHEN p.status = N'locked' THEN 1 ELSE 0 END) AS locked_posts
    FROM dbo.posts AS p
    LEFT JOIN comment_totals AS cm ON cm.post_id = p.id
    WHERE p.category_id IS NOT NULL
    GROUP BY p.category_id
)
SELECT c.id AS category_id,
       c.name AS category_name,
       ISNULL(t.total_posts, 0) AS total_posts,
       ISNULL(t.total_comments, 0) AS total_comments,
       ISNULL(t.locked_posts, 0) AS locked_posts,
       latest.id AS latest_post_id,
       latest.title AS latest_post_title,
       latest.created_at AS latest_post_at
FROM dbo.categories AS c
LEFT JOIN category_totals AS t ON t.category_id = c.id
OUTER APPLY (
    SELECT TOP (1) p.id, p.title, p.created_at
    FROM dbo.posts AS p
    WHERE p.category_id = c.id
    ORDER BY p.created_at DESC, p.id DESC
) AS latest;
GO

-- 2. Trung bình số bình luận trên tất cả bài, kể cả bài chưa có bình luận.
CREATE OR ALTER FUNCTION dbo.fn_get_category_comment_rate(@category_id INT)
RETURNS DECIMAL(19, 2)
AS
BEGIN
    DECLARE @rate DECIMAL(19, 2);
    SELECT @rate = CAST(total_comments AS DECIMAL(28, 4)) / NULLIF(total_posts, 0)
    FROM dbo.vw_category_statistics
    WHERE category_id = @category_id;

    RETURN ISNULL(@rate, 0);
END;
GO

-- 3. Trả ID qua OUTPUT. Nhận chuỗi dài để kiểm tra trước khi SQL Server cắt dữ liệu.
CREATE OR ALTER PROCEDURE dbo.sp_create_category
    @name NVARCHAR(MAX),
    @description NVARCHAR(MAX) = NULL,
    @category_id INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET @category_id = NULL;
    SET @name = NULLIF(LTRIM(RTRIM(@name)), N'');
    SET @description = NULLIF(LTRIM(RTRIM(@description)), N'');

    IF @name IS NULL OR DATALENGTH(@name) > 300
        THROW 51201, N'Tên chuyên mục không được để trống hoặc dài quá 150 ký tự.', 1;
    IF DATALENGTH(@description) > 1000
        THROW 51202, N'Mô tả chuyên mục dài quá 500 ký tự.', 1;

    -- UQ_categories_name phân xử cả hai yêu cầu tạo trùng tên cùng lúc.
    BEGIN TRY
        INSERT INTO dbo.categories (name, description) VALUES (@name, @description);
        SET @category_id = CONVERT(INT, SCOPE_IDENTITY());
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() IN (2601, 2627)
            THROW 51203, N'Tên chuyên mục đã tồn tại.', 1;
        THROW;
    END CATCH
END;
GO

-- 4. Chặn cả lệnh DELETE nếu bất kỳ chuyên mục nào còn bài.
-- Kiểm tra trực tiếp posts để không phụ thuộc vào bộ đếm post_count.
CREATE OR ALTER TRIGGER dbo.trg_categories_prevent_delete
ON dbo.categories
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM deleted AS d
        JOIN dbo.posts AS p WITH (HOLDLOCK) ON p.category_id = d.id
    )
        THROW 51204, N'Chuyên mục còn bài viết. Hãy chuyển hoặc gộp bài trước khi xóa.', 1;

    DELETE c
    FROM dbo.categories AS c
    JOIN deleted AS d ON d.id = c.id;
END;
GO

-- 5. Xóa chuyên mục rỗng và ghi nhật ký trong cùng một giao dịch.
-- Khi được gọi trong giao dịch ngoài, chỉ hoàn tác tới điểm lưu nếu còn hợp lệ.
CREATE OR ALTER PROCEDURE dbo.sp_tx_delete_category_safe
    @category_id INT,
    @actor_user_id INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @outer_tran INT = @@TRANCOUNT, @old_value NVARCHAR(MAX);
    BEGIN TRY
        IF @outer_tran = 0 BEGIN TRANSACTION;
        ELSE SAVE TRANSACTION delete_category;

        SELECT @old_value = (
            SELECT id AS category_id, name, description, post_count
            FROM dbo.categories WITH (UPDLOCK, HOLDLOCK)
            WHERE id = @category_id
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );
        IF @old_value IS NULL
            THROW 51205, N'Chuyên mục cần xóa không tồn tại.', 1;

        -- Trigger kiểm tra cả khi gọi qua thủ tục lẫn khi DELETE trực tiếp.
        DELETE FROM dbo.categories WHERE id = @category_id;

        INSERT INTO dbo.audit_logs
            (user_id, action, target_table, target_id, old_value, description)
        VALUES
            (@actor_user_id, N'DELETE_CATEGORY', N'categories', @category_id,
             @old_value, N'Xóa chuyên mục rỗng');

        IF @outer_tran = 0 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @outer_tran = 0 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        ELSE IF XACT_STATE() = 1 ROLLBACK TRANSACTION delete_category;
        THROW;
    END CATCH
END;
GO

-- 5b. Gộp nguồn vào đích. Giữ nguyên id bài viết nên không mất bình luận/báo cáo.
CREATE OR ALTER PROCEDURE dbo.sp_tx_merge_categories
    @source_category_id INT,
    @target_category_id INT,
    @actor_user_id INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @outer_tran INT = @@TRANCOUNT, @moved_posts INT;
    DECLARE @old_value NVARCHAR(MAX), @new_value NVARCHAR(MAX);
    BEGIN TRY
        IF @outer_tran = 0 BEGIN TRANSACTION;
        ELSE SAVE TRANSACTION merge_categories;

        IF @source_category_id = @target_category_id
            THROW 51206, N'Chuyên mục nguồn và đích phải khác nhau.', 1;

        IF (SELECT COUNT(*) FROM dbo.categories WITH (UPDLOCK, HOLDLOCK)
            WHERE id IN (@source_category_id, @target_category_id)) <> 2
            THROW 51207, N'Chuyên mục nguồn hoặc đích không tồn tại.', 1;

        SELECT @old_value = (
            SELECT id AS category_id, name, description, post_count
            FROM dbo.categories WHERE id = @source_category_id
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );

        -- Trigger trg_posts_sync_category_count của file 03 đồng bộ cả hai bộ đếm.
        UPDATE dbo.posts WITH (HOLDLOCK)
        SET category_id = @target_category_id, updated_at = SYSDATETIME()
        WHERE category_id = @source_category_id;
        SET @moved_posts = @@ROWCOUNT;

        DELETE FROM dbo.categories WHERE id = @source_category_id;
        SELECT @new_value = (
            SELECT id AS category_id, name, post_count, @moved_posts AS moved_posts
            FROM dbo.categories WHERE id = @target_category_id
            FOR JSON PATH, WITHOUT_ARRAY_WRAPPER
        );

        INSERT INTO dbo.audit_logs
            (user_id, action, target_table, target_id, old_value, new_value, description)
        VALUES
            (@actor_user_id, N'MERGE_CATEGORIES', N'categories', @source_category_id,
             @old_value, @new_value, CONCAT(N'Đã chuyển ', @moved_posts,
             N' bài sang chuyên mục #', @target_category_id, N' và xóa chuyên mục nguồn.'));

        IF @outer_tran = 0 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @outer_tran = 0 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        ELSE IF XACT_STATE() = 1 ROLLBACK TRANSACTION merge_categories;
        THROW;
    END CATCH
END;
GO
