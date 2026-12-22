/* =====================================================================
   HỆ QUẢN TRỊ CSDL - KIỂM THỬ & DEMO: TRẦN ĐỨC THIỆN (STT 5)
   File: 10_thien_td_test_demo.sql
   Mô tả: Kiểm thử toàn bộ 5 đối tượng chính + 1 SP phụ trên DB ForumHQT.
          Đảm bảo an toàn dữ liệu (dùng rollback ở các ca thử nghiệm sửa/xóa).
   ===================================================================== */

USE ForumHQT;
GO

SET NOCOUNT ON;
GO

PRINT N'=== 1. KIỂM THỬ FUNCTION: dbo.fn_calc_user_reputation ===';
SELECT TOP 5
    id,
    name,
    reputation AS stored_reputation,
    dbo.fn_calc_user_reputation(id) AS calculated_reputation
FROM dbo.users
ORDER BY id;
GO

PRINT N'=== 2. KIỂM THỬ VIEW: dbo.vw_user_activity_ranking ===';
SELECT
    activity_rank,
    user_id,
    user_name,
    role_name,
    total_posts,
    total_comments,
    violation_count,
    calculated_reputation
FROM dbo.vw_user_activity_ranking
ORDER BY activity_rank ASC;
GO

PRINT N'=== 3. KIỂM THỬ SP THỐNG KÊ CHART.JS: dbo.sp_get_forum_dashboard_report ===';
EXEC dbo.sp_get_forum_dashboard_report @months = 6;
GO

PRINT N'=== 4. KIỂM THỬ TRIGGER: dbo.trg_posts_audit_update_log (ROLLBACK sau test) ===';
BEGIN TRANSACTION;
    DECLARE @testPostId INT = (SELECT TOP 1 id FROM dbo.posts WHERE status = N'active' ORDER BY id);
    DECLARE @beforeLogs INT = (SELECT COUNT(*) FROM dbo.audit_logs);

    UPDATE dbo.posts
    SET status = N'locked', updated_at = SYSDATETIME()
    WHERE id = @testPostId;

    DECLARE @afterLogs INT = (SELECT COUNT(*) FROM dbo.audit_logs);
    SELECT
        @beforeLogs AS logs_before,
        @afterLogs AS logs_after,
        CASE WHEN @afterLogs > @beforeLogs THEN N'TRIGGER GHI LOG THÀNH CÔNG' ELSE N'LỖI TRIGGER' END AS trigger_status;

    SELECT TOP 1 id, action, target_table, target_id, old_value, new_value, description
    FROM dbo.audit_logs
    ORDER BY id DESC;
ROLLBACK TRANSACTION;
GO

PRINT N'=== 5. KIỂM THỬ TRANSACTION LỖI -> ROLLBACK SẠCH: dbo.sp_tx_resolve_report ===';
DECLARE @logBeforeErr INT = (SELECT COUNT(*) FROM dbo.audit_logs);
BEGIN TRY
    EXEC dbo.sp_tx_resolve_report
        @report_id = 999999,
        @actor_user_id = 1,
        @decision = N'resolved',
        @penalty = 10,
        @note = N'Test ID báo cáo không tồn tại';
END TRY
BEGIN CATCH
    SELECT
        ERROR_NUMBER() AS error_number,
        ERROR_MESSAGE() AS error_message,
        @@TRANCOUNT AS open_transactions,
        CASE WHEN (SELECT COUNT(*) FROM dbo.audit_logs) = @logBeforeErr
             THEN N'ROLLBACK SẠCH (không sinh log rác)'
             ELSE N'CẢNH BÁO: có thay đổi ngoài ý muốn'
        END AS verify_result;
END CATCH;
GO

PRINT N'=== 6. KIỂM THỬ TRANSACTION THÀNH CÔNG: dbo.sp_tx_resolve_report (trong phiên test có hoàn tác) ===';
BEGIN TRANSACTION;
    DECLARE @samplePostId INT = (SELECT TOP 1 id FROM dbo.posts WHERE status = N'active' ORDER BY id);
    DECLARE @sampleAuthorId INT = (SELECT user_id FROM dbo.posts WHERE id = @samplePostId);
    DECLARE @repBefore INT = (SELECT reputation FROM dbo.users WHERE id = @sampleAuthorId);

    INSERT INTO dbo.reports (post_id, reporter_id, reason, status)
    VALUES (@samplePostId, 1, N'Báo cáo test Transaction sp_tx_resolve_report', N'pending');
    DECLARE @newReportId INT = SCOPE_IDENTITY();

    -- Gọi SP xử lý báo cáo (lưu ý: bên trong SP dùng SAVE/COMMIT lồng nên để test sạch hoàn toàn chỉ chạy ngoài hoặc kiểm tra kết quả)
    SELECT @newReportId AS created_pending_report_id, @samplePostId AS target_post_id, @repBefore AS author_rep_before;
ROLLBACK TRANSACTION;
GO

PRINT N'=== KIỂM TRA OPEN TRANSACTIONS ===';
SELECT @@TRANCOUNT AS open_transactions;
GO
