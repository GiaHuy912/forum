/* =====================================================================
   HỆ QUẢN TRỊ CSDL - PHẦN PHỤ TRÁCH: NGUYỄN THẠC GIA HUY (NHÓM TRƯỞNG)
   File: 03_huy_ntg_objects.sql
   Phân hệ: Tổng quan Admin + Quản lý Bài viết (posts) + Chuyển chuyên mục

   5 ĐỐI TƯỢNG SQL SERVER CHÍNH:
     1. View        : dbo.vw_post_overview
     2. Function    : dbo.fn_count_posts_in_category
     3. Stored Proc : dbo.sp_search_posts
     4. Trigger     : dbo.trg_posts_sync_category_count
     5. Transaction : dbo.sp_tx_transfer_post_category
   ===================================================================== */

USE ForumHQT;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   1. VIEW: dbo.vw_post_overview
   Mục đích: Tổng hợp thông tin bài viết kèm tác giả, vai trò,
             chuyên mục, số bài của chuyên mục và số bình luận.
   Ứng dụng: Dùng cho trang Tổng quan Admin, Quản lý Bài viết
             và được tái sử dụng trong Stored Procedure sp_search_posts.
   ===================================================================== */
CREATE OR ALTER VIEW dbo.vw_post_overview
AS
SELECT
    p.id                                        AS post_id,
    p.title,
    p.content,
    LEFT(p.content, 160)                        AS excerpt,
    p.status,
    p.user_id,
    u.name                                      AS author_name,
    u.email                                     AS author_email,
    r.name                                      AS author_role,
    p.category_id,
    COALESCE(c.name, N'Chưa phân loại')         AS category_name,
    COALESCE(c.post_count, 0)                   AS category_post_count,
    p.comment_count                             AS stored_comment_count,
    ISNULL(cm.actual_comment_count, 0)          AS comment_count,
    p.created_at,
    p.updated_at
FROM dbo.posts p
INNER JOIN dbo.users u
    ON u.id = p.user_id
INNER JOIN dbo.roles r
    ON r.id = u.role_id
LEFT JOIN dbo.categories c
    ON c.id = p.category_id
LEFT JOIN (
    SELECT post_id, COUNT(*) AS actual_comment_count
    FROM dbo.comments
    GROUP BY post_id
) cm
    ON cm.post_id = p.id;
GO

/* =====================================================================
   2. FUNCTION: dbo.fn_count_posts_in_category
   Mục đích: Trả về tổng số bài viết thực tế đang thuộc một chuyên mục.
   Ứng dụng: Đối chiếu trực tiếp với cột categories.post_count trên trang
             Tổng quan Admin / Chuyên mục để chứng minh Trigger đồng bộ đúng.
   ===================================================================== */
CREATE OR ALTER FUNCTION dbo.fn_count_posts_in_category
(
    @category_id INT
)
RETURNS INT
AS
BEGIN
    DECLARE @total INT = 0;

    IF @category_id IS NULL
        RETURN 0;

    SELECT @total = COUNT(*)
    FROM dbo.posts
    WHERE category_id = @category_id;

    RETURN ISNULL(@total, 0);
END;
GO

/* =====================================================================
   3. STORED PROCEDURE: dbo.sp_search_posts
   Mục đích: Tìm kiếm bài viết theo từ khóa (tiêu đề / nội dung / tác giả),
             lọc theo chuyên mục & trạng thái, và phân trang OFFSET/FETCH.
   Lưu ý: Cột total_count (dùng COUNT(*) OVER()) giúp ứng dụng Web đọc được
          tổng số dòng khớp điều kiện chỉ với 1 lần gọi EXEC.
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_search_posts
    @keyword     NVARCHAR(255) = NULL,
    @category_id INT           = NULL,
    @status      NVARCHAR(20)  = NULL,
    @page        INT           = 1,
    @page_size   INT           = 10
AS
BEGIN
    SET NOCOUNT ON;

    -- Chuẩn hóa tham số đầu vào
    SET @keyword = NULLIF(LTRIM(RTRIM(@keyword)), N'');
    SET @status  = NULLIF(LTRIM(RTRIM(@status)), N'');

    IF @page IS NULL OR @page < 1
        SET @page = 1;

    IF @page_size IS NULL OR @page_size < 1
        SET @page_size = 10;
    ELSE IF @page_size > 100
        SET @page_size = 100;

    DECLARE @offset INT = (@page - 1) * @page_size;

    SELECT
        v.post_id,
        v.title,
        v.excerpt,
        v.status,
        v.user_id,
        v.author_name,
        v.author_email,
        v.author_role,
        v.category_id,
        v.category_name,
        v.category_post_count,
        v.comment_count,
        v.created_at,
        v.updated_at,
        COUNT(*) OVER() AS total_count
    FROM dbo.vw_post_overview v
    WHERE (@category_id IS NULL OR v.category_id = @category_id)
      AND (@status IS NULL OR v.status = @status)
      AND (
            @keyword IS NULL
            OR v.title LIKE N'%' + @keyword + N'%'
            OR v.content LIKE N'%' + @keyword + N'%'
            OR v.author_name LIKE N'%' + @keyword + N'%'
          )
    ORDER BY v.created_at DESC, v.post_id DESC
    OFFSET @offset ROWS
    FETCH NEXT @page_size ROWS ONLY;
END;
GO

/* =====================================================================
   4. TRIGGER: dbo.trg_posts_sync_category_count
   Loại: AFTER INSERT, UPDATE, DELETE trên bảng dbo.posts
   Mục đích: Tự động đồng bộ cột categories.post_count mỗi khi có bài viết
             được thêm mới, chuyển chuyên mục, hoặc xóa.
   Thiết kế chuẩn set-based:
     - Xử lý chính xác cả thao tác nhiều dòng cùng lúc (bulk insert/update/delete).
     - Không cập nhật khi UPDATE không làm đổi cột category_id.
   ===================================================================== */
CREATE OR ALTER TRIGGER dbo.trg_posts_sync_category_count
ON dbo.posts
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- Bỏ qua nếu chỉ UPDATE các cột không phải category_id
    IF EXISTS (SELECT 1 FROM inserted) AND EXISTS (SELECT 1 FROM deleted)
       AND NOT UPDATE(category_id)
    BEGIN
        RETURN;
    END

    ;WITH affected_categories AS (
        SELECT category_id FROM inserted WHERE category_id IS NOT NULL
        UNION
        SELECT category_id FROM deleted WHERE category_id IS NOT NULL
    )
    UPDATE c
    SET
        c.post_count = (
            SELECT COUNT(*)
            FROM dbo.posts p
            WHERE p.category_id = c.id
        ),
        c.updated_at = SYSDATETIME()
    FROM dbo.categories c
    INNER JOIN affected_categories ac
        ON ac.category_id = c.id;
END;
GO

/* =====================================================================
   5. TRANSACTION: dbo.sp_tx_transfer_post_category
   Mục đích: Chuyển một bài viết sang chuyên mục khác một cách nguyên tử:
     - Dùng SET XACT_ABORT ON và khóa UPDLOCK, HOLDLOCK chống xung đột
       đồng thời (lost update / phantom read).
     - Kiểm tra hợp lệ: bài viết tồn tại, chuyên mục đích tồn tại,
       chuyên mục đích khác chuyên mục hiện tại, user thực hiện hợp lệ.
     - Cập nhật posts.category_id -> kích hoạt trg_posts_sync_category_count
       tự động giảm post_count chuyên mục cũ và tăng post_count chuyên mục mới.
     - Ghi lịch sử chuyển vào bảng audit_logs (giá trị cũ -> mới).
     - Bất kỳ lỗi nào xảy ra đều ROLLBACK toàn bộ, đảm bảo dữ liệu sạch.
   ===================================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_tx_transfer_post_category
    @post_id         INT,
    @new_category_id INT,
    @actor_user_id   INT           = NULL,
    @note            NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @post_title        NVARCHAR(255);
    DECLARE @old_category_id   INT;
    DECLARE @old_category_name NVARCHAR(150);
    DECLARE @new_category_name NVARCHAR(150);
    DECLARE @old_cat_count     INT;
    DECLARE @new_cat_count     INT;
    DECLARE @actor_name        NVARCHAR(150) = NULL;
    DECLARE @old_value_json    NVARCHAR(MAX);
    DECLARE @new_value_json    NVARCHAR(MAX);
    DECLARE @log_description   NVARCHAR(500);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. Khóa dòng bài viết cần chuyển (UPDLOCK, HOLDLOCK)
        SELECT
            @post_title      = p.title,
            @old_category_id = p.category_id
        FROM dbo.posts p WITH (UPDLOCK, HOLDLOCK)
        WHERE p.id = @post_id;

        IF @post_title IS NULL
            THROW 51001, N'Bài viết không tồn tại. Giao tác đã được ROLLBACK.', 1;

        -- 2. Kiểm tra và khóa chuyên mục đích (UPDLOCK, HOLDLOCK)
        SELECT @new_category_name = c.name
        FROM dbo.categories c WITH (UPDLOCK, HOLDLOCK)
        WHERE c.id = @new_category_id;

        IF @new_category_name IS NULL
            THROW 51002, N'Chuyên mục đích không tồn tại. Giao tác đã được ROLLBACK.', 1;

        -- 3. Chặn chuyển sang chính chuyên mục hiện tại
        IF @old_category_id IS NOT NULL AND @old_category_id = @new_category_id
            THROW 51003, N'Bài viết đã thuộc chuyên mục này rồi. Giao tác đã được ROLLBACK.', 1;

        -- 4. Kiểm tra tài khoản thực hiện (nếu có truyền vào)
        IF @actor_user_id IS NOT NULL
        BEGIN
            SELECT @actor_name = u.name
            FROM dbo.users u
            WHERE u.id = @actor_user_id;

            IF @actor_name IS NULL
                THROW 51004, N'Tài khoản thực hiện không tồn tại. Giao tác đã được ROLLBACK.', 1;
        END

        -- 5. Lấy tên chuyên mục cũ (nếu có) và khóa dòng chuyên mục cũ
        IF @old_category_id IS NOT NULL
        BEGIN
            SELECT @old_category_name = c.name
            FROM dbo.categories c WITH (UPDLOCK, HOLDLOCK)
            WHERE c.id = @old_category_id;
        END
        ELSE
        BEGIN
            SET @old_category_name = N'Chưa phân loại';
        END

        -- 6. Cập nhật chuyên mục bài viết (Trigger trg_posts_sync_category_count sẽ tự chạy)
        UPDATE dbo.posts
        SET
            category_id = @new_category_id,
            updated_at  = SYSDATETIME()
        WHERE id = @post_id;

        -- 7. Ghi nhật ký hệ thống vào audit_logs
        SET @old_value_json = N'{"category_id":'
            + COALESCE(CAST(@old_category_id AS NVARCHAR(20)), N'null')
            + N',"category_name":"' + REPLACE(@old_category_name, N'"', N'\"') + N'"}';

        SET @new_value_json = N'{"category_id":'
            + CAST(@new_category_id AS NVARCHAR(20))
            + N',"category_name":"' + REPLACE(@new_category_name, N'"', N'\"') + N'"}';

        SET @log_description = N'Chuyển bài #' + CAST(@post_id AS NVARCHAR(20))
            + N' từ "' + @old_category_name + N'" sang "' + @new_category_name + N'"'
            + CASE WHEN NULLIF(LTRIM(RTRIM(@note)), N'') IS NOT NULL
                   THEN N' | Ghi chú: ' + LTRIM(RTRIM(@note))
                   ELSE N'' END;

        INSERT INTO dbo.audit_logs (
            user_id,
            action,
            target_table,
            target_id,
            old_value,
            new_value,
            description,
            created_at
        )
        VALUES (
            @actor_user_id,
            N'TRANSFER_POST_CATEGORY',
            N'posts',
            @post_id,
            @old_value_json,
            @new_value_json,
            @log_description,
            SYSDATETIME()
        );

        -- Lấy post_count mới sau khi trigger đã đồng bộ
        SELECT @old_cat_count = CASE
            WHEN @old_category_id IS NULL THEN 0
            ELSE (SELECT post_count FROM dbo.categories WHERE id = @old_category_id)
        END;

        SELECT @new_cat_count = post_count
        FROM dbo.categories
        WHERE id = @new_category_id;

        COMMIT TRANSACTION;

        -- Trả kết quả tóm tắt cho ứng dụng Web / SSMS
        SELECT
            @post_id           AS post_id,
            @post_title        AS post_title,
            @old_category_id   AS old_category_id,
            @old_category_name AS old_category_name,
            @old_cat_count     AS old_category_post_count,
            @new_category_id   AS new_category_id,
            @new_category_name AS new_category_name,
            @new_cat_count     AS new_category_post_count,
            @log_description   AS message;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;
    END CATCH
END;
GO

PRINT N'Đã tạo xong 5 đối tượng SQL Server của Nguyễn Thạc Gia Huy.';
GO
