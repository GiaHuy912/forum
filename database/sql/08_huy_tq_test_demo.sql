/* Trịnh Quang Huy | Chạy cả file sau 07 trong một cửa sổ SSMS mới.
   Dữ liệu thử nằm trong các giao dịch riêng và được hoàn tác, kể cả khi kiểm thử lỗi. */
USE ForumHQT;
GO
SET NOCOUNT ON;
IF @@TRANCOUNT <> 0 OR (2 & @@OPTIONS) = 2
BEGIN
    RAISERROR(N'Hãy dùng cửa sổ mới với IMPLICIT_TRANSACTIONS OFF và không có giao dịch đang mở.', 16, 1);
    RETURN;
END;

DECLARE @author INT, @another INT;
SELECT @author = MIN(u.id), @another = MAX(u.id)
FROM dbo.users AS u WHERE u.is_active = 1 AND NOT EXISTS (
    SELECT 1 FROM dbo.audit_logs AS a WHERE a.user_id = u.id AND a.action = N'CREATE_COMMENT'
        AND a.created_at > DATEADD(SECOND, -60, SYSDATETIME())
);
IF @author IS NULL OR @another = @author
    THROW 51815, N'Cần hai tài khoản hoạt động chưa gửi trong 60 giây qua. Hãy thử lại sau.', 1;
DECLARE @post INT, @keep INT, @other INT, @locked INT, @before INT, @locked_before INT;
SELECT TOP (1) @post = p.id, @keep = c.id, @before = p.comment_count
FROM dbo.posts AS p JOIN dbo.comments AS c ON c.post_id = p.id
WHERE p.status = N'active' ORDER BY p.id, c.id;
SELECT @other = MIN(id) FROM dbo.posts WHERE status = N'active' AND id <> @post;
SELECT TOP (1) @locked = id, @locked_before = comment_count FROM dbo.posts WHERE status = N'locked' ORDER BY id;
IF @post IS NULL OR @other IS NULL OR @locked IS NULL
    THROW 51801, N'Cần dữ liệu mẫu file 02: người dùng, hai bài mở, bình luận và bài khóa.', 1;
IF @before <> dbo.fn_count_post_comments(@post) OR @locked_before <> dbo.fn_count_post_comments(@locked)
    THROW 51802, N'Bộ đếm ban đầu không khớp dữ liệu thực tế.', 1;

-- 1. Tạo bình luận gốc, con, cháu. So sánh cột lưu với hàm đếm thực tế.
DECLARE @root INT, @child INT, @grandchild INT, @sibling INT, @removed INT, @report INT;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.sp_add_comment @post, @author, N'Các bạn ôn phần giao dịch thế nào?', NULL, @root OUTPUT;
    EXEC dbo.sp_add_comment @post, @author, N'Mình thực hành với hai phiên SSMS.', @root, @child OUTPUT;
    EXEC dbo.sp_add_comment @post, @author, N'Mình sẽ thử cách này.', @child, @grandchild OUTPUT;

    SELECT comment_id, post_title, author_name, content, parent_id, parent_author_name, parent_content
    FROM dbo.vw_comment_details WHERE comment_id IN (@root, @child, @grandchild) ORDER BY comment_id;
    SELECT @before AS before_add, comment_count AS after_add, dbo.fn_count_post_comments(id) AS actual_count
    FROM dbo.posts WHERE id = @post;
    IF NOT EXISTS (SELECT 1 FROM dbo.vw_comment_details WHERE comment_id = @root AND parent_id IS NULL)
       OR NOT EXISTS (SELECT 1 FROM dbo.vw_comment_details WHERE comment_id = @grandchild
                      AND parent_id = @child AND parent_content = N'Mình thực hành với hai phiên SSMS.')
       OR (SELECT comment_count FROM dbo.posts WHERE id = @post) <> @before + 3
       OR dbo.fn_count_post_comments(@post) <> @before + 3
        THROW 51803, N'Lỗi hiển thị hoặc đếm bình luận ở cấp cháu.', 1;

    -- Sửa nhiều dòng cùng lúc, sau đó gán lại chính nội dung cũ: chỉ có 2 nhật ký.
    UPDATE dbo.comments SET content = CONCAT(content, N' [đã sửa]') WHERE id IN (@child, @grandchild);
    UPDATE dbo.comments SET content = content WHERE id = @child;
    IF (SELECT COUNT(*) FROM dbo.audit_logs WHERE action = N'UPDATE_COMMENT' AND target_table = N'comments'
        AND target_id IN (@child, @grandchild)) <> 2
       OR NOT EXISTS (SELECT 1 FROM dbo.audit_logs WHERE action = N'UPDATE_COMMENT' AND target_id = @child
                      AND JSON_VALUE(old_value, '$.content') = N'Mình thực hành với hai phiên SSMS.'
                      AND JSON_VALUE(new_value, '$.content') = N'Mình thực hành với hai phiên SSMS. [đã sửa]')
        THROW 51804, N'Nhật ký sửa bình luận không chính xác.', 1;

    -- Một UPDATE chuyển cả nhánh: trừ đúng ở bài cũ và cộng đúng ở bài mới.
    DECLARE @other_before INT = dbo.fn_count_post_comments(@other);
    UPDATE dbo.comments SET post_id = @other WHERE id IN (@root, @child, @grandchild);
    IF (SELECT comment_count FROM dbo.posts WHERE id = @post) <> @before
       OR (SELECT comment_count FROM dbo.posts WHERE id = @other) <> @other_before + 3
        THROW 51812, N'Chuyển nhánh chưa đồng bộ cả hai bài.', 1;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

-- 2. Ghi thẳng hai dòng để chứng minh chính trigger chặn cả lệnh, không chỉ SP.
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO dbo.comments (post_id, user_id, content) VALUES
        (@post, @author, N'Dòng trên bài đang mở'), (@locked, @author, N'Dòng trên bài đã khóa');
    THROW 51805, N'Trigger không chặn bài khóa.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51302 THROW;
    SELECT ERROR_NUMBER() AS error_code, ERROR_MESSAGE() AS expected_error;
END CATCH;
IF dbo.fn_count_post_comments(@locked) <> @locked_before OR dbo.fn_count_post_comments(@post) <> @before
   OR EXISTS (SELECT 1 FROM dbo.posts WHERE id IN (@post, @locked) AND comment_count <> dbo.fn_count_post_comments(id))
    THROW 51806, N'Còn dữ liệu sau lần ghi vào bài bị khóa.', 1;

-- 3. Xóa đúng nhánh: một gốc, hai con và một cháu có báo cáo. Giữ nguyên các nhánh khác.
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.sp_add_comment @post, @author, N'Nhánh cần xóa', @keep, @root OUTPUT;
    EXEC dbo.sp_add_comment @post, @author, N'Trả lời thứ nhất', @root, @child OUTPUT;
    EXEC dbo.sp_add_comment @post, @author, N'Trả lời thứ hai', @root, @sibling OUTPUT;
    EXEC dbo.sp_add_comment @post, @author, N'Trả lời cấp cháu', @child, @grandchild OUTPUT;
    INSERT INTO dbo.reports (comment_id, reporter_id, reason) VALUES (@grandchild, @author, N'Báo cáo thử');
    SET @report = CONVERT(INT, SCOPE_IDENTITY());
    DECLARE @before_delete INT = (SELECT comment_count FROM dbo.posts WHERE id = @post);

    SAVE TRANSACTION before_delete;
    EXEC dbo.sp_tx_delete_comment_tree @comment_id = @root, @actor_user_id = @author,
         @deleted_count = @removed OUTPUT;
    IF @before_delete <> @before + 4 OR @removed <> 4
       OR EXISTS (SELECT 1 FROM dbo.comments WHERE id IN (@root, @child, @sibling, @grandchild))
       OR NOT EXISTS (SELECT 1 FROM dbo.comments WHERE id = @keep AND post_id = @post)
       OR (SELECT comment_count FROM dbo.posts WHERE id = @post) <> @before
       OR dbo.fn_count_post_comments(@post) <> @before
       OR NOT EXISTS (SELECT 1 FROM dbo.reports WHERE id = @report AND comment_id IS NULL AND post_id = @post)
       OR NOT EXISTS (SELECT 1 FROM dbo.audit_logs WHERE action = N'DELETE_COMMENT_TREE'
                      AND target_id = @root AND target_table = N'comments' AND user_id = @author
                      AND JSON_VALUE(old_value, '$.deleted_count') = 4
                      AND JSON_VALUE(old_value, '$.report_links[0].comment_id') = @grandchild)
        THROW 51807, N'Xóa nhánh, đồng bộ đếm, lưu báo cáo hoặc nhật ký chưa đúng.', 1;
    SELECT @before_delete AS before_delete, @removed AS deleted_count, comment_count AS after_delete,
           dbo.fn_count_post_comments(id) AS actual_count, @keep AS unaffected_comment_id
    FROM dbo.posts WHERE id = @post;
    SELECT action, target_id, old_value, description FROM dbo.audit_logs
    WHERE action = N'DELETE_COMMENT_TREE' AND target_id = @root;

    -- Quay lại ngay trước khi xóa: cả nhánh, bộ đếm và báo cáo phải được khôi phục cùng nhau.
    ROLLBACK TRANSACTION before_delete;
    IF (SELECT COUNT(*) FROM dbo.comments WHERE id IN (@root, @child, @sibling, @grandchild)) <> 4
       OR (SELECT comment_count FROM dbo.posts WHERE id = @post) <> @before_delete
       OR NOT EXISTS (SELECT 1 FROM dbo.reports WHERE id = @report AND comment_id = @grandchild AND post_id IS NULL)
       OR EXISTS (SELECT 1 FROM dbo.audit_logs WHERE action = N'DELETE_COMMENT_TREE' AND target_id = @root)
        THROW 51813, N'Hoàn tác xóa chưa khôi phục trọn vẹn dữ liệu.', 1;

    -- 3b. Làm hỏng bước cuối của chính thủ tục, sau khi đã xóa, đổi bộ đếm và chuyển báo cáo.
    -- Trigger thử được tạo trong giao dịch ngoài, chỉ nhận diện nhánh thử của phiên này.
    SELECT id, parent_id, post_id, user_id, content, @root AS root_id, @report AS report_id, @before AS expected_count
    INTO #huy_delete_fixture FROM dbo.comments WHERE id IN (@root, @child, @sibling, @grandchild);
    DECLARE @audit_before INT = (SELECT COUNT(*) FROM dbo.audit_logs WHERE target_table = N'comments'
                                 AND target_id IN (@root, @child, @sibling, @grandchild));
    EXEC(N'CREATE TRIGGER dbo.trg_huy_tq_demo_audit_failure ON dbo.audit_logs AFTER INSERT AS
    BEGIN
        SET NOCOUNT ON;
        -- Cho phép thủ tục quay về savepoint trước khi ném lại lỗi cho giao dịch gọi.
        SET XACT_ABORT OFF;
        IF EXISTS (
            SELECT 1 FROM inserted AS i
            JOIN #huy_delete_fixture AS f ON f.root_id = i.target_id
            JOIN dbo.posts AS p ON p.id = f.post_id
            JOIN dbo.reports AS r ON r.id = f.report_id AND r.post_id = p.id AND r.comment_id IS NULL
            WHERE i.action = N''DELETE_COMMENT_TREE'' AND i.target_table = N''comments''
              AND JSON_VALUE(i.old_value, ''$.deleted_count'') = 4
              AND p.comment_count = f.expected_count AND dbo.fn_count_post_comments(p.id) = p.comment_count
        ) AND NOT EXISTS (SELECT 1 FROM #huy_delete_fixture AS f JOIN dbo.comments AS c ON c.id = f.id)
            THROW 51820, N''Lỗi thử tại bước ghi nhật ký sau khi xóa 4 bình luận và chuyển báo cáo.'', 1;
    END;');
    BEGIN TRY
        EXEC dbo.sp_tx_delete_comment_tree @root, @author;
        THROW 51821, N'Không gây được lỗi tại bước ghi nhật ký xóa.', 1;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 51820 THROW;
        -- Chưa ROLLBACK giao dịch ngoài: các dòng thử phải có lại nhờ CATCH trong thủ tục.
        IF @@TRANCOUNT <> 1 OR EXISTS (
            SELECT id, parent_id, post_id, user_id, content FROM #huy_delete_fixture
            EXCEPT SELECT id, parent_id, post_id, user_id, content FROM dbo.comments
        ) OR dbo.fn_count_post_comments(@post) <> @before_delete
          OR (SELECT comment_count FROM dbo.posts WHERE id = @post) <> @before_delete
          OR NOT EXISTS (SELECT 1 FROM dbo.reports WHERE id = @report AND post_id IS NULL AND comment_id = @grandchild)
          OR (SELECT COUNT(*) FROM dbo.audit_logs WHERE target_table = N'comments'
              AND target_id IN (@root, @child, @sibling, @grandchild)) <> @audit_before
          OR EXISTS (SELECT 1 FROM dbo.audit_logs WHERE action = N'DELETE_COMMENT_TREE' AND target_id = @root)
            THROW 51822, N'Giao dịch lỗi chưa khôi phục đủ cây, bộ đếm, báo cáo hoặc nhật ký.', 1;
        SELECT ERROR_NUMBER() AS expected_error, ERROR_MESSAGE() AS failure_point,
               @before_delete AS before_delete, p.comment_count AS restored_count,
               dbo.fn_count_post_comments(p.id) AS actual_count, r.comment_id AS restored_report_target,
               (SELECT COUNT(*) FROM dbo.audit_logs WHERE action = N'DELETE_COMMENT_TREE' AND target_id = @root) AS delete_logs
        FROM dbo.posts AS p JOIN dbo.reports AS r ON r.id = @report WHERE p.id = @post;
    END CATCH;
    -- THROW có thể làm giao dịch ngoài không thể COMMIT. Luôn hoàn tác cả dữ liệu thử và DDL.
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

-- Kiểm thử bổ sung: sai bài cha, quan hệ vòng, gửi trùng và xóa ID không tồn tại.
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.sp_add_comment @other, @author, N'Trả lời nhầm bài', @keep;
    THROW 51808, N'Đã cho phép trả lời chéo bài.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51304 THROW;
    SELECT ERROR_NUMBER() AS error_code, ERROR_MESSAGE() AS expected_error;
END CATCH;

BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @a INT, @b INT;
    EXEC dbo.sp_add_comment @post, @author, N'Bình luận A', NULL, @a OUTPUT;
    EXEC dbo.sp_add_comment @post, @author, N'Bình luận B', @a, @b OUTPUT;
    UPDATE dbo.comments SET parent_id = @b WHERE id = @a;
    THROW 51814, N'Đã cho phép vòng lặp A → B → A.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51306 THROW;
    SELECT ERROR_NUMBER() AS error_code, ERROR_MESSAGE() AS expected_error;
END CATCH;

BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @recent INT;
    EXEC dbo.sp_add_comment @post, @author, N'Kiểm tra gửi lặp', @keep, @recent OUTPUT;
    UPDATE dbo.comments SET created_at = DATEADD(SECOND, -20, SYSDATETIME()) WHERE id = @recent;
    EXEC dbo.sp_add_comment @post, @author, N'Kiểm tra gửi lặp', @keep;
    THROW 51809, N'Đã cho phép đăng trùng liên tiếp.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51307 OR ERROR_STATE() NOT BETWEEN 1 AND 10 THROW;
    SELECT ERROR_NUMBER() AS error_code, ERROR_STATE() AS wait_seconds, ERROR_MESSAGE() AS expected_error;
END CATCH;

-- 4. Hai bài, hai người, có trả lời. Lượt thứ sáu vẫn bị chặn dù xóa lượt đầu.
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @first INT;
    EXEC dbo.sp_add_comment @post, @author, N'Lượt đầu tiên', NULL, @first OUTPUT;
    INSERT INTO dbo.comments (user_id, post_id, parent_id, content) VALUES
        (@author, @post, @keep, N'Trả lời thứ hai'), (@author, @other, NULL, N'Lượt thứ ba'),
        (@author, @post, NULL, N'Lượt thứ tư'), (@author, @other, NULL, N'Lượt thứ năm'),
        (@another, @other, NULL, N'Lượt thứ năm');
    UPDATE dbo.audit_logs SET created_at = DATEADD(SECOND, -40, SYSDATETIME())
    WHERE action = N'CREATE_COMMENT' AND target_table = N'comments' AND target_id = @first;
    EXEC dbo.sp_tx_delete_comment_tree @first, @author;
    IF (SELECT COUNT(*) FROM dbo.audit_logs WHERE action = N'CREATE_COMMENT' AND user_id = @author
        AND created_at > DATEADD(SECOND, -60, SYSDATETIME())) <> 5
        THROW 51816, N'Không ghi đủ lượt gửi hoặc đã tính nhầm tác giả.', 1;
    EXEC dbo.sp_add_comment @other, @author, N'Lượt thứ sáu, khác nội dung';
    THROW 51817, N'Đã cho gửi quá 5 lượt trong 60 giây.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51309 OR ERROR_STATE() NOT BETWEEN 1 AND 20 THROW;
    SELECT ERROR_NUMBER() AS error_code, ERROR_STATE() AS wait_seconds, ERROR_MESSAGE() AS expected_error;
END CATCH;

-- Hai lượt mới cần hai chỗ trống: đợi lượt thứ tư kể từ mới nhất, không chỉ lượt cũ nhất.
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @sample TABLE (id INT, content NVARCHAR(20));
    INSERT INTO dbo.comments (post_id, user_id, content)
    OUTPUT inserted.id, inserted.content INTO @sample VALUES
        (@post, @author, N'Một'), (@post, @author, N'Hai'), (@post, @author, N'Ba'),
        (@post, @author, N'Bốn'), (@post, @author, N'Năm');
    UPDATE a SET created_at = DATEADD(SECOND, CASE s.content WHEN N'Một' THEN -50 ELSE -30 END, SYSDATETIME())
    FROM dbo.audit_logs AS a JOIN @sample AS s ON s.id = a.target_id
    WHERE a.action = N'CREATE_COMMENT' AND s.content IN (N'Một', N'Hai');
    INSERT INTO dbo.comments (post_id, user_id, content) VALUES
        (@other, @author, N'Sáu'), (@other, @author, N'Bảy'), (@other, @another, N'Hợp lệ riêng');
    THROW 51818, N'Đã cho phép ghi hàng loạt vượt hạn mức.', 1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    IF ERROR_NUMBER() <> 51309 OR ERROR_STATE() NOT BETWEEN 25 AND 30 THROW;
    SELECT ERROR_NUMBER() AS batch_error, ERROR_STATE() AS wait_seconds, ERROR_MESSAGE() AS expected_error;
END CATCH;

-- Đúng mốc 30 và 60 giây phải được gửi tiếp. Chỉ dời thời điểm của dòng thử, không cần chờ.
BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @boundary INT;
    EXEC dbo.sp_add_comment @post, @author, N'Thử mốc thời gian', NULL, @boundary OUTPUT;
    INSERT INTO dbo.comments (post_id, user_id, content) VALUES
        (@post, @author, N'A1'), (@post, @author, N'A2'), (@post, @author, N'A3'), (@post, @author, N'A4');
    UPDATE dbo.comments SET created_at = DATEADD(SECOND, -30, SYSDATETIME()) WHERE id = @boundary;
    UPDATE dbo.audit_logs SET created_at = DATEADD(SECOND, -60, SYSDATETIME())
    WHERE action = N'CREATE_COMMENT' AND target_id = @boundary;
    EXEC dbo.sp_add_comment @post, @author, N'Thử mốc thời gian';
    IF dbo.fn_count_post_comments(@post) <> @before + 6
        THROW 51819, N'Không gửi được sau khi hết hạn.', 1;
    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;

-- @root đã bị hoàn tác. Lần gọi độc lập này phải tự đóng giao dịch khi thất bại.
BEGIN TRY
    EXEC dbo.sp_tx_delete_comment_tree @comment_id = @root, @actor_user_id = @author;
    THROW 51810, N'Không phát hiện bình luận cần xóa không tồn tại.', 1;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 51308 THROW;
    SELECT ERROR_NUMBER() AS error_code, ERROR_MESSAGE() AS expected_error;
END CATCH;

-- Đo trạng thái ngoài câu truy vấn bảng: bản thân SELECT có thể có giao dịch tự động.
IF @@TRANCOUNT <> 0 OR XACT_STATE() <> 0
    THROW 51823, N'Còn giao dịch thử đang mở.', 1;
IF dbo.fn_count_post_comments(@post) <> @before
   OR OBJECT_ID(N'dbo.trg_huy_tq_demo_audit_failure', N'TR') IS NOT NULL
   OR OBJECT_ID(N'tempdb..#huy_delete_fixture') IS NOT NULL
   OR EXISTS (SELECT 1 FROM dbo.posts WHERE comment_count <> dbo.fn_count_post_comments(id))
   OR (SELECT comment_count FROM dbo.posts WHERE id = @post) <> @before
   OR EXISTS (SELECT 1 FROM dbo.reports WHERE id = @report)
   OR EXISTS (SELECT 1 FROM dbo.audit_logs WHERE target_table = N'comments' AND target_id = @root)
    THROW 51811, N'Chưa hoàn tác hết dữ liệu thử hoặc còn giao dịch mở.', 1;
SELECT N'ĐẠT – ROLLBACK SẠCH' AS result, @@TRANCOUNT AS open_transactions, XACT_STATE() AS transaction_state;
GO
