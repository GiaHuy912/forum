/* Vũ Huy Hoàng | Chạy cả file sau 05 trong cửa sổ SSMS mới.
   Dùng dữ liệu mẫu ForumHQT. Các dòng thử và nhật ký của chúng được hoàn tác. */
USE ForumHQT;
GO
SET NOCOUNT ON;
IF @@TRANCOUNT <> 0
    THROW 51900, N'Hãy chạy demo trong một phiên không có giao dịch đang mở.', 1;

DECLARE @admin INT = (SELECT id FROM dbo.users WHERE email = N'admin@test.com');
DECLARE @study INT = (SELECT id FROM dbo.categories WHERE name = N'Học tập');
DECLARE @before INT = (SELECT COUNT(*) FROM dbo.posts WHERE category_id = @study);
IF @admin IS NULL OR @before = 0
    THROW 51901, N'Cần tài khoản admin@test.com và chuyên mục Học tập có bài như file 02.', 1;

-- 1. Thống kê theo chuyên mục. Học tập trong bộ mẫu có 5 bình luận / 4 bài = 1,25.
SELECT category_name, total_posts, total_comments, locked_posts,
       latest_post_title, latest_post_at,
       dbo.fn_get_category_comment_rate(category_id) AS comments_per_post
FROM dbo.vw_category_statistics
ORDER BY category_id;

-- 2. Chỉ chấp nhận đúng lỗi trùng tên, kể cả khi người dùng nhập thừa khoảng trắng.
BEGIN TRY
    EXEC dbo.sp_create_category @name = N'  Học tập  ';
    THROW 51902, N'Lỗi kiểm thử: đã tạo được tên trùng.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51203 THROW;
    SELECT ERROR_NUMBER() AS error_code, ERROR_MESSAGE() AS expected_error;
END CATCH;

-- 3. Xóa Học tập phải bị trigger chặn. Không được để lại nhật ký xóa.
DECLARE @logs INT = (SELECT COUNT(*) FROM dbo.audit_logs
                     WHERE target_table = N'categories' AND target_id = @study);
BEGIN TRY
    EXEC dbo.sp_tx_delete_category_safe @category_id = @study, @actor_user_id = @admin;
    THROW 51903, N'Lỗi kiểm thử: đã xóa chuyên mục còn bài.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51204 THROW;
    SELECT ERROR_NUMBER() AS error_code, ERROR_MESSAGE() AS expected_error;
END CATCH;

IF @@TRANCOUNT <> 0
   OR NOT EXISTS (SELECT 1 FROM dbo.categories WHERE id = @study)
   OR @before <> (SELECT COUNT(*) FROM dbo.posts WHERE category_id = @study)
   OR @logs <> (SELECT COUNT(*) FROM dbo.audit_logs
                WHERE target_table = N'categories' AND target_id = @study)
    THROW 51904, N'Lỗi kiểm thử: giao dịch xóa chưa hoàn tác đầy đủ.', 1;
SELECT N'ROLLBACK SẠCH' AS result, @before AS posts_kept;

-- 4 và 5. Tạo các chuyên mục tạm để không phải gộp bài của nhóm.
DECLARE @empty INT, @src INT, @dst INT, @post INT, @latest INT;
DECLARE @suffix NVARCHAR(36) = CONVERT(NVARCHAR(36), NEWID());
DECLARE @empty_name NVARCHAR(150) = N'Rỗng ' + @suffix;
DECLARE @src_name NVARCHAR(150) = N'Nguồn ' + @suffix;
DECLARE @dst_name NVARCHAR(150) = N'Đích ' + @suffix;
BEGIN TRY
    BEGIN TRANSACTION;

    EXEC dbo.sp_create_category @name = @empty_name, @category_id = @empty OUTPUT;
    IF NOT EXISTS (SELECT 1 FROM dbo.vw_category_statistics
                   WHERE category_id = @empty AND total_posts = 0 AND total_comments = 0
                     AND latest_post_id IS NULL AND dbo.fn_get_category_comment_rate(@empty) = 0)
        THROW 51905, N'Lỗi thống kê chuyên mục rỗng.', 1;

    EXEC dbo.sp_tx_delete_category_safe @category_id = @empty, @actor_user_id = @admin;
    IF EXISTS (SELECT 1 FROM dbo.categories WHERE id = @empty)
       OR NOT EXISTS (SELECT 1 FROM dbo.audit_logs WHERE action = N'DELETE_CATEGORY'
                      AND target_table = N'categories' AND target_id = @empty AND user_id = @admin)
        THROW 51906, N'Lỗi xóa chuyên mục rỗng hoặc ghi nhật ký.', 1;
    SELECT N'XÓA CHUYÊN MỤC RỖNG THÀNH CÔNG' AS result, @empty AS deleted_id;

    EXEC dbo.sp_create_category @name = @src_name, @category_id = @src OUTPUT;
    EXEC dbo.sp_create_category @name = @dst_name, @category_id = @dst OUTPUT;
    DECLARE @now DATETIME2(0) = SYSDATETIME();
    INSERT INTO dbo.posts (user_id, category_id, title, content, status, created_at)
    VALUES (@admin, @dst, N'Bài có sẵn', N'Demo', N'active', @now);
    INSERT INTO dbo.posts (user_id, category_id, title, content, status, created_at)
    VALUES (@admin, @src, N'Bài có bình luận', N'Demo', N'active', @now);
    SET @post = CONVERT(INT, SCOPE_IDENTITY());
    INSERT INTO dbo.comments (post_id, user_id, content) VALUES (@post, @admin, N'Bình luận thử');
    INSERT INTO dbo.posts (user_id, category_id, title, content, status, created_at)
    VALUES (@admin, @src, N'Bài mới nhất', N'Demo', N'locked', @now);
    SET @latest = CONVERT(INT, SCOPE_IDENTITY());

    EXEC dbo.sp_tx_merge_categories @source_category_id = @src,
         @target_category_id = @dst, @actor_user_id = @admin;
    IF EXISTS (SELECT 1 FROM dbo.categories WHERE id = @src)
       OR (SELECT COUNT(*) FROM dbo.posts WHERE category_id = @dst AND id IN (@post, @latest)) <> 2
       OR NOT EXISTS (SELECT 1 FROM dbo.categories WHERE id = @dst AND post_count = 3)
       OR NOT EXISTS (SELECT 1 FROM dbo.vw_category_statistics
                      WHERE category_id = @dst AND total_posts = 3 AND locked_posts = 1
                        AND total_comments = 1 AND latest_post_id = @latest
                        AND dbo.fn_get_category_comment_rate(@dst) = 0.33)
       OR NOT EXISTS (SELECT 1 FROM dbo.audit_logs WHERE action = N'MERGE_CATEGORIES'
                      AND target_table = N'categories' AND target_id = @src AND user_id = @admin
                      AND JSON_VALUE(new_value, '$.category_id') = @dst
                      AND JSON_VALUE(new_value, '$.moved_posts') = 2)
        THROW 51907, N'Lỗi gộp bài, thống kê hoặc nhật ký.', 1;

    SELECT N'GỘP THÀNH CÔNG' AS result, total_posts, total_comments, locked_posts, latest_post_title
    FROM dbo.vw_category_statistics WHERE category_id = @dst;
    SELECT action, target_id, user_id, old_value, new_value, description
    FROM dbo.audit_logs WHERE target_table = N'categories' AND target_id IN (@empty, @src)
    ORDER BY id;

    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

SELECT N'ĐẠT – đã hoàn tác dữ liệu demo' AS result, @@TRANCOUNT AS open_transactions;
GO
