/* =====================================================================
   HỆ QUẢN TRỊ CSDL - KỊCH BẢN TEST & DEMO TRỰC TIẾP (2-3 PHÚT)
   Thành viên: Nguyễn Thạc Gia Huy (Nhóm trưởng)
   File: 04_huy_ntg_test_demo.sql
   Mục đích: Kiểm thử toàn bộ 5 đối tượng SQL Server + kịch bản ROLLBACK.
   ===================================================================== */

USE ForumHQT;
GO

SET NOCOUNT ON;
GO

PRINT N'--- 1. TEST VIEW: dbo.vw_post_overview ---';
SELECT TOP 5
    post_id,
    title,
    author_name,
    author_role,
    category_name,
    comment_count,
    status
FROM dbo.vw_post_overview
ORDER BY created_at DESC;
GO

PRINT N'--- 2. TEST FUNCTION: dbo.fn_count_posts_in_category (đối chiếu post_count) ---';
SELECT
    c.id,
    c.name,
    c.post_count                                AS stored_post_count,
    dbo.fn_count_posts_in_category(c.id)        AS fn_actual_count,
    CASE
        WHEN c.post_count = dbo.fn_count_posts_in_category(c.id) THEN N'KHỚP'
        ELSE N'LỆCH'
    END                                         AS check_sync
FROM dbo.categories c
ORDER BY c.id;
GO

PRINT N'--- 3. TEST STORED PROCEDURE: dbo.sp_search_posts (tìm kiếm + lọc + phân trang) ---';
EXEC dbo.sp_search_posts
    @keyword     = N'SQL',
    @category_id = NULL,
    @status      = N'active',
    @page        = 1,
    @page_size   = 5;
GO

PRINT N'--- 4. TEST TRANSACTION HỢP LỆ + TRIGGER TỰ ĐỒNG BỘ post_count ---';
DECLARE @demoPostId INT;
DECLARE @origCatId  INT;
DECLARE @destCatId  INT;
DECLARE @adminId    INT = (SELECT id FROM dbo.users WHERE email = N'admin@test.com');

SELECT TOP 1
    @demoPostId = p.id,
    @origCatId  = p.category_id
FROM dbo.posts p
ORDER BY p.id;

SELECT TOP 1 @destCatId = c.id
FROM dbo.categories c
WHERE c.id <> @origCatId
ORDER BY c.id;

PRINT N'>> Trước khi chuyển:';
SELECT id, name, post_count, dbo.fn_count_posts_in_category(id) AS fn_count
FROM dbo.categories
WHERE id IN (@origCatId, @destCatId);

-- Chuyển chuyên mục (kích hoạt trigger + ghi audit_logs)
EXEC dbo.sp_tx_transfer_post_category
    @post_id         = @demoPostId,
    @new_category_id = @destCatId,
    @actor_user_id   = @adminId,
    @note            = N'Test demo chuyển chuyên mục hợp lệ';

PRINT N'>> Sau khi chuyển:';
SELECT id, name, post_count, dbo.fn_count_posts_in_category(id) AS fn_count
FROM dbo.categories
WHERE id IN (@origCatId, @destCatId);

-- Chuyển trả lại chuyên mục ban đầu để dữ liệu sạch như trước khi demo
EXEC dbo.sp_tx_transfer_post_category
    @post_id         = @demoPostId,
    @new_category_id = @origCatId,
    @actor_user_id   = @adminId,
    @note            = N'Hoàn trả chuyên mục sau khi test';
GO

PRINT N'--- 5. TEST TRANSACTION LỖI (ID CHUYÊN MỤC SAI -> ROLLBACK SẠCH) ---';
DECLARE @badPostId INT = (SELECT MIN(id) FROM dbo.posts);
DECLARE @beforeLogCount INT = (SELECT COUNT(*) FROM dbo.audit_logs);

BEGIN TRY
    EXEC dbo.sp_tx_transfer_post_category
        @post_id         = @badPostId,
        @new_category_id = 999999,
        @actor_user_id   = 1,
        @note            = N'Cố tình chọn ID sai để kiểm chứng ROLLBACK';
END TRY
BEGIN CATCH
    PRINT N'>> Bắt lỗi thành công (đã ROLLBACK): ' + ERROR_MESSAGE();
END CATCH;

DECLARE @afterLogCount INT = (SELECT COUNT(*) FROM dbo.audit_logs);
SELECT
    @beforeLogCount AS audit_logs_before,
    @afterLogCount  AS audit_logs_after,
    CASE WHEN @beforeLogCount = @afterLogCount THEN N'ROLLBACK SẠCH' ELSE N'LỖI!' END AS rollback_check;
GO

PRINT N'--- 6. XEM NHẬT KÝ audit_logs MỚI NHẤT ---';
SELECT TOP 5
    id, user_id, action, target_table, target_id, old_value, new_value, description, created_at
FROM dbo.audit_logs
ORDER BY id DESC;
GO
