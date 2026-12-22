/* Trịnh Quang Huy | Chạy sau 07, nhấn F5 cả file trong một cửa sổ SSMS mới.
   Mọi thay đổi trong bài demo đều được hoàn tác. */
USE ForumHQT;
GO
SET NOCOUNT ON;
IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2
BEGIN
    RAISERROR(N'Hãy mở cửa sổ mới với IMPLICIT_TRANSACTIONS OFF.', 16, 1);
    RETURN;
END;

-- Chọn bài và tác giả từ dữ liệu mẫu, không cần nhập ID.
DECLARE @post INT = (SELECT MIN(id) FROM dbo.posts WHERE status = N'active');
DECLARE @locked INT = (SELECT MIN(id) FROM dbo.posts WHERE status = N'locked');
DECLARE @author INT = (SELECT MIN(id) FROM dbo.users AS u WHERE is_active = 1 AND NOT EXISTS (
    SELECT 1 FROM dbo.audit_logs WHERE user_id = u.id AND action = N'CREATE_COMMENT'
        AND created_at > DATEADD(SECOND, -60, SYSDATETIME())
));
IF @post IS NULL OR @locked IS NULL OR @author IS NULL
    THROW 51801, N'Cần bài mở, bài khóa và một tài khoản chưa gửi trong 60 giây qua.', 1;

DECLARE @before INT = dbo.fn_count_post_comments(@post);
DECLARE @root INT, @child INT, @grandchild INT, @report INT, @removed INT;
BEGIN TRY
    BEGIN TRANSACTION;
    -- 1. Đăng ba cấp: gốc → con → cháu. Trigger tự cập nhật số lượng.
    EXEC dbo.sp_add_comment @post, @author, N'Ôn thi SQL thế nào?', NULL, @root OUTPUT;
    EXEC dbo.sp_add_comment @post, @author, N'Mình luyện giao dịch.', @root, @child OUTPUT;
    EXEC dbo.sp_add_comment @post, @author, N'Thử ROLLBACK nhé.', @child, @grandchild OUTPUT;
    SELECT comment_id, author_name, content, parent_id, parent_content
    FROM dbo.vw_comment_details WHERE comment_id IN (@root, @child, @grandchild) ORDER BY comment_id;
    SELECT @before AS before_add, comment_count AS after_add, dbo.fn_count_post_comments(id) AS actual_count
    FROM dbo.posts WHERE id = @post;
    IF dbo.fn_count_post_comments(@post) <> @before + 3
       OR (SELECT comment_count FROM dbo.posts WHERE id = @post) <> @before + 3
        THROW 51802, N'Bộ đếm phải tăng 3.', 1;

    -- 2. Xóa cả nhánh, giữ báo cáo của cháu bằng cách chuyển nó về bài viết.
    INSERT INTO dbo.reports (comment_id, reporter_id, reason) VALUES (@grandchild, @author, N'Báo cáo thử');
    SET @report = CONVERT(INT, SCOPE_IDENTITY());
    SAVE TRANSACTION before_delete;
    BEGIN TRY
        EXEC dbo.sp_tx_delete_comment_tree @root, @author, @removed OUTPUT;
        SELECT @removed AS deleted_count, comment_count AS after_delete FROM dbo.posts WHERE id = @post;
        IF @removed <> 3 OR dbo.fn_count_post_comments(@post) <> @before
           OR (SELECT comment_count FROM dbo.posts WHERE id = @post) <> @before
           OR NOT EXISTS (SELECT 1 FROM dbo.reports WHERE id = @report AND post_id = @post AND comment_id IS NULL)
           OR NOT EXISTS (SELECT 1 FROM dbo.audit_logs WHERE action = N'DELETE_COMMENT_TREE' AND target_id = @root)
            THROW 51803, N'Xóa nhánh, chuyển báo cáo hoặc ghi nhật ký chưa đúng.', 1;

        -- 3. Giả lập lỗi sau khi thủ tục xóa xong nhưng giao dịch ngoài chưa COMMIT.
        RAISERROR(N'Lỗi thử sau khi xóa nhánh.', 16, 20);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50000 OR ERROR_STATE() <> 20 OR XACT_STATE() <> 1 THROW;
        ROLLBACK TRANSACTION before_delete;
        IF (SELECT COUNT(*) FROM dbo.comments WHERE id IN (@root, @child, @grandchild)) <> 3
           OR (SELECT comment_count FROM dbo.posts WHERE id = @post) <> @before + 3
           OR NOT EXISTS (SELECT 1 FROM dbo.reports WHERE id = @report AND comment_id = @grandchild AND post_id IS NULL)
           OR EXISTS (SELECT 1 FROM dbo.audit_logs WHERE action = N'DELETE_COMMENT_TREE' AND target_id = @root)
            THROW 51804, N'Hoàn tác chưa khôi phục đủ dữ liệu.', 1;
        SELECT ERROR_MESSAGE() AS expected_error, comment_count AS restored_count,
               dbo.fn_count_post_comments(id) AS actual_count FROM dbo.posts WHERE id = @post;
    END CATCH;
    ROLLBACK TRANSACTION; -- Dọn cả ba bình luận và báo cáo vừa tạo.
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

-- 4. Ghi trực tiếp, không qua thủ tục: trigger phải chặn bài khóa.
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO dbo.comments (post_id, user_id, content) VALUES (@locked, @author, N'Thử bài khóa');
    THROW 51805, N'Không chặn bài khóa.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51302 THROW;
    SELECT ERROR_NUMBER() AS error_code, ERROR_MESSAGE() AS expected_error;
END CATCH;

-- 5. Cùng nội dung, cùng vị trí trong 30 giây.
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.sp_add_comment @post, @author, N'Kiểm tra gửi trùng';
    EXEC dbo.sp_add_comment @post, @author, N'Kiểm tra gửi trùng';
    THROW 51806, N'Không chặn gửi trùng.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51307 THROW;
    SELECT ERROR_NUMBER() AS error_code, ERROR_MESSAGE() AS expected_error;
END CATCH;

-- 6. Gửi đủ 5 nội dung khác nhau, lượt thứ 6 trong 60 giây phải bị chặn.
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO dbo.comments (post_id, user_id, content) VALUES
        (@post, @author, N'Lượt 1'), (@post, @author, N'Lượt 2'), (@post, @author, N'Lượt 3'),
        (@post, @author, N'Lượt 4'), (@post, @author, N'Lượt 5');
    EXEC dbo.sp_add_comment @post, @author, N'Lượt 6';
    THROW 51807, N'Không chặn lượt thứ 6.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51309 THROW;
    SELECT ERROR_NUMBER() AS error_code, ERROR_MESSAGE() AS expected_error;
END CATCH;

IF @@TRANCOUNT <> 0 OR dbo.fn_count_post_comments(@post) <> @before
   OR EXISTS (SELECT 1 FROM dbo.posts WHERE comment_count <> dbo.fn_count_post_comments(id))
   OR EXISTS (SELECT 1 FROM dbo.reports WHERE id = @report)
   OR EXISTS (SELECT 1 FROM dbo.audit_logs WHERE target_table = N'comments' AND target_id = @root)
    THROW 51808, N'Còn dữ liệu thử hoặc sai bộ đếm.', 1;
SELECT N'ĐẠT – ROLLBACK SẠCH' AS result, @@TRANCOUNT AS open_transactions;
GO
