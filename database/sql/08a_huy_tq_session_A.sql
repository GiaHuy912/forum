/* Trịnh Quang Huy | SSMS: hai cửa sổ riêng, F5 cả file theo thứ tự A → B → A → B.
   A lần 1 giữ giao dịch xóa mở. A lần 2 chỉ ROLLBACK giao dịch thử của chính cửa sổ này.
   Chỉ chạy trên ForumHQT dùng để demo. Nếu dừng giữa chừng, đóng cả hai kết nối, KHÔNG COMMIT. */
USE ForumHQT;
SET NOCOUNT ON;
IF (2 & @@OPTIONS) = 2
BEGIN
    RAISERROR(N'Hãy dùng cửa sổ mới với IMPLICIT_TRANSACTIONS OFF.', 16, 1);
    RETURN;
END;

-- A2. Bảng tạm cục bộ chỉ xuất hiện bên trong giao dịch thử của A1.
IF @@TRANCOUNT <> 0
BEGIN
    IF @@TRANCOUNT <> 1 OR OBJECT_ID(N'tempdb..#huy_tq_deleting') IS NULL
    BEGIN
        RAISERROR(N'Hãy dùng cửa sổ A mới, không có giao dịch khác.', 16, 1);
        RETURN;
    END;
    ROLLBACK TRANSACTION;
    IF NOT EXISTS (
        SELECT 1 FROM ##huy_tq_reply_target AS t
        JOIN dbo.comments AS r ON r.id = t.root_id AND r.post_id = t.post_id
        JOIN dbo.comments AS c ON c.id = t.child_id AND c.parent_id = r.id
        JOIN dbo.posts AS p ON p.id = r.post_id
        WHERE t.session_a = @@SPID AND p.comment_count = t.before_count
          AND dbo.fn_count_post_comments(p.id) = t.before_count
          AND NOT EXISTS (SELECT 1 FROM dbo.audit_logs WHERE action = N'DELETE_COMMENT_TREE' AND target_id = r.id)
    )
        THROW 51831, N'A: không khôi phục đúng nhánh, bộ đếm hoặc nhật ký.', 1;
    DROP TABLE ##huy_tq_reply_target;
    SELECT N'A2 – Đã hoàn tác xóa. Chạy lại B.' AS result, @@SPID AS session_a, @@TRANCOUNT AS open_transactions;
    RETURN;
END;

-- A1. Chọn một nhánh thật có con. Chỉ chia sẻ các ID và số đếm trước khi khóa dữ liệu.
IF OBJECT_ID(N'tempdb..##huy_tq_reply_target') IS NOT NULL
    THROW 51832, N'Đã có phiên A. Hãy hoàn tất bản demo đang chạy trước.', 1;
DECLARE @root INT, @child INT, @post INT, @before INT, @removed INT, @actor INT;
SELECT TOP (1) @root = r.id, @child = c.id, @post = p.id, @before = p.comment_count
FROM dbo.comments AS r JOIN dbo.comments AS c ON c.parent_id = r.id
JOIN dbo.posts AS p ON p.id = r.post_id
WHERE p.status = N'active' AND r.parent_id IS NULL ORDER BY r.id, c.id;
SELECT @actor = MIN(u.id) FROM dbo.users AS u WHERE u.is_active = 1 AND NOT EXISTS (
    SELECT 1 FROM dbo.audit_logs AS a WHERE a.user_id = u.id AND a.action = N'CREATE_COMMENT'
        AND a.created_at > DATEADD(SECOND, -60, SYSDATETIME())
);
IF @root IS NULL OR @actor IS NULL OR @before <> dbo.fn_count_post_comments(@post)
    THROW 51833, N'Cần bài mở có nhánh trả lời, bộ đếm đúng và một tài khoản chưa gửi trong 60 giây.', 1;

SELECT @@SPID AS session_a, @root AS root_id, @child AS child_id, @post AS post_id,
       @actor AS actor_id, @before AS before_count INTO ##huy_tq_reply_target;
BEGIN TRY
    BEGIN TRANSACTION;
    CREATE TABLE #huy_tq_deleting (root_id INT NOT NULL);
    INSERT INTO #huy_tq_deleting VALUES (@root);
    EXEC dbo.sp_tx_delete_comment_tree @root, @actor, @removed OUTPUT;
    IF @removed < 2 OR EXISTS (SELECT 1 FROM dbo.comments WHERE id IN (@root, @child))
       OR dbo.fn_count_post_comments(@post) <> @before - @removed
       OR (SELECT comment_count FROM dbo.posts WHERE id = @post) <> @before - @removed
        THROW 51834, N'A: xóa nhánh hoặc bộ đếm không đúng.', 1;
    SELECT N'A1 – Đang giữ khóa. Chạy B, sau đó quay lại A nhấn F5.' AS result, @@SPID AS session_a,
           @root AS root_id, @before AS before_count, @removed AS deleted_count,
           dbo.fn_count_post_comments(@post) AS count_in_a, @@TRANCOUNT AS open_transactions;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    DROP TABLE IF EXISTS ##huy_tq_reply_target;
    THROW;
END CATCH;
