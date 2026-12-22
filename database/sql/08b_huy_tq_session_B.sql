/* Trịnh Quang Huy | Cửa sổ B, F5 cả file sau mỗi lần chạy A. Không cần nhập ID.
   B1: chờ khóa tối đa 2 giây, bắt đúng lỗi 1222. B2: trả lời lại sau khi A hoàn tác, rồi dọn dữ liệu. */
USE ForumHQT;
SET NOCOUNT ON;
IF @@TRANCOUNT <> 0 OR @@LOCK_TIMEOUT <> -1 OR (2 & @@OPTIONS) = 2
BEGIN
    RAISERROR(N'Hãy mở cửa sổ B mới, dùng IMPLICIT_TRANSACTIONS OFF và LOCK_TIMEOUT mặc định.', 16, 1);
    RETURN;
END;

DECLARE @retry BIT = CASE WHEN OBJECT_ID(N'tempdb..#huy_tq_retry') IS NULL THEN 0 ELSE 1 END;
IF @retry = 0
BEGIN
    IF OBJECT_ID(N'tempdb..##huy_tq_reply_target') IS NULL
        THROW 51835, N'Chạy A lần 1 trước, giữ nguyên cả hai cửa sổ.', 1;
    -- Chưa đụng vào các bảng A đang khóa. Giữ lại đúng mục tiêu cho lần gửi sau.
    SELECT session_a, root_id, post_id, actor_id, before_count INTO #huy_tq_retry FROM ##huy_tq_reply_target;
END
ELSE IF OBJECT_ID(N'tempdb..##huy_tq_reply_target') IS NOT NULL
    THROW 51836, N'Cần quay lại cửa sổ A và nhấn F5 để hoàn tác trước khi chạy B lần 2.', 1;

DECLARE @session_a INT, @root INT, @post INT, @actor INT, @before INT, @reply INT, @during INT;
SELECT @session_a = session_a, @root = root_id, @post = post_id, @actor = actor_id, @before = before_count
FROM #huy_tq_retry;
IF @session_a = @@SPID OR @root IS NULL
    THROW 51837, N'Cửa sổ B phải sử dụng kết nối khác A.', 1;

DECLARE @started DATETIME2(3) = SYSDATETIME();
SET LOCK_TIMEOUT 2000;
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC dbo.sp_add_comment @post, @actor, N'Trả lời trong lúc xóa nhánh', @root, @reply OUTPUT;
    IF @retry = 0
        THROW 51838, N'B không bị chặn. Chưa giữ khóa ở A hoặc A đã hoàn tác quá sớm.', 1;
    SET @during = dbo.fn_count_post_comments(@post);
    IF @during <> @before + 1 OR (SELECT comment_count FROM dbo.posts WHERE id = @post) <> @during
       OR NOT EXISTS (SELECT 1 FROM dbo.comments WHERE id = @reply AND parent_id = @root AND post_id = @post)
        THROW 51839, N'B: gửi lại không gắn đúng cha hoặc bộ đếm không tăng 1.', 1;
    ROLLBACK TRANSACTION;
    SET LOCK_TIMEOUT -1;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    SET LOCK_TIMEOUT -1;
    IF @retry = 0 AND ERROR_NUMBER() = 1222
    BEGIN
        SELECT N'B1 – Đã bị chặn. Quay lại A nhấn F5.' AS result, @session_a AS session_a, @@SPID AS session_b,
               @root AS root_id, ERROR_NUMBER() AS expected_error, DATEDIFF(MILLISECOND, @started, SYSDATETIME()) AS waited_ms,
               @@TRANCOUNT AS open_transactions;
        RETURN;
    END;
    DROP TABLE IF EXISTS #huy_tq_retry;
    THROW;
END CATCH;

DROP TABLE #huy_tq_retry;
DECLARE @orphans INT = (SELECT COUNT(*) FROM dbo.comments AS c
    LEFT JOIN dbo.comments AS parent ON parent.id = c.parent_id AND parent.post_id = c.post_id
    WHERE c.parent_id IS NOT NULL AND parent.id IS NULL);
IF @orphans <> 0 OR EXISTS (SELECT 1 FROM dbo.posts WHERE comment_count <> dbo.fn_count_post_comments(id))
   OR dbo.fn_count_post_comments(@post) <> @before
   OR EXISTS (SELECT 1 FROM dbo.comments WHERE id = @reply)
   OR EXISTS (SELECT 1 FROM dbo.audit_logs WHERE action = N'CREATE_COMMENT' AND target_id = @reply)
    THROW 51840, N'Còn bình luận mồ côi, sai bộ đếm hoặc chưa hoàn tác sạch.', 1;
SELECT N'B2 – ĐẠT: trả lời thành công sau khi nhả khóa, đã hoàn tác.' AS result,
       @session_a AS session_a, @@SPID AS session_b, @before AS before_count, @during AS with_reply,
       dbo.fn_count_post_comments(@post) AS after_rollback, @orphans AS orphans, @@TRANCOUNT AS open_transactions;
