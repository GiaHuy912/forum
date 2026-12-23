/* =====================================================================
   FILE CHẠY THỬ NHANH KHI BÁO CÁO MÔN HỆ QUẢN TRỊ CSDL (ForumHQT)
   Cách dùng: Mở file này trong SSMS -> bôi đen từng mục -> nhấn F5.
   Lưu ý: Các phần test thêm/sửa/chuyển chuyên mục đều bọc trong
          BEGIN TRAN ... ROLLBACK nên KHÔNG làm hỏng dữ liệu thật.
   ===================================================================== */

USE ForumHQT;
GO

/* =====================================================================
   PHẦN 1: KIỂM TRA TỔNG QUAN DỮ LIỆU (chứng minh Web & SSMS chung DB)
   ===================================================================== */
SELECT N'users' AS bang, COUNT(*) AS so_dong FROM dbo.users
UNION ALL SELECT N'roles', COUNT(*) FROM dbo.roles
UNION ALL SELECT N'permissions', COUNT(*) FROM dbo.permissions
UNION ALL SELECT N'categories', COUNT(*) FROM dbo.categories
UNION ALL SELECT N'posts', COUNT(*) FROM dbo.posts
UNION ALL SELECT N'comments', COUNT(*) FROM dbo.comments
UNION ALL SELECT N'reports', COUNT(*) FROM dbo.reports
UNION ALL SELECT N'audit_logs', COUNT(*) FROM dbo.audit_logs;
GO

-- Xem 5 bài viết mới nhất (dùng ngay sau khi TẠO BÀI trên Web)
SELECT TOP 5 id, title, user_id, category_id, status, comment_count, created_at
FROM dbo.posts
ORDER BY id DESC;
GO

-- Xem 5 tài khoản mới nhất (dùng ngay sau khi ĐĂNG KÝ trên Web)
SELECT TOP 5 u.id, u.name, u.email, r.name AS role_name, u.reputation, u.created_at
FROM dbo.users u
JOIN dbo.roles r ON r.id = u.role_id
ORDER BY u.id DESC;
GO

-- Xem 10 nhật ký gần nhất (chứng minh Trigger tự ghi audit_logs)
SELECT TOP 10 id, user_id, action, target_table, target_id, description, created_at
FROM dbo.audit_logs
ORDER BY id DESC;
GO


/* =====================================================================
   PHẦN 2: DEMO VIEW (4 Views)
   ===================================================================== */
-- 2.1 Tổng quan bài viết
SELECT TOP 10 * FROM dbo.vw_post_overview ORDER BY post_id DESC;
GO

-- 2.2 Thống kê chuyên mục
SELECT * FROM dbo.vw_category_statistics ORDER BY total_posts DESC;
GO

-- 2.3 Chi tiết bình luận lồng nhau (kèm tên tác giả & bình luận cha)
SELECT TOP 15 comment_id, post_id, author_name, parent_id, parent_author_name, content
FROM dbo.vw_comment_details
ORDER BY post_id, comment_id;
GO

-- 2.4 Bảng xếp hạng thành viên tích cực
SELECT * FROM dbo.vw_user_activity_ranking ORDER BY calculated_reputation DESC;
GO


/* =====================================================================
   PHẦN 3: DEMO SCALAR FUNCTION (4 Functions)
   ===================================================================== */
SELECT
    c.id,
    c.name AS ten_chuyen_muc,
    c.post_count AS cot_dem_trigger,
    dbo.fn_count_posts_in_category(c.id) AS ham_dem_thuc_te,
    dbo.fn_get_category_comment_rate(c.id) AS tb_binh_luan_tren_bai
FROM dbo.categories c
ORDER BY c.id;
GO

SELECT
    p.id,
    p.title,
    p.comment_count AS cot_dem_trigger,
    dbo.fn_count_post_comments(p.id) AS ham_dem_thuc_te
FROM dbo.posts p
WHERE p.id IN (1, 2, 7, 8, 15)
ORDER BY p.id;
GO

SELECT TOP 10
    u.id,
    u.name,
    dbo.fn_calc_user_reputation(u.id) AS diem_uy_tin_tinh_toan
FROM dbo.users u
ORDER BY diem_uy_tin_tinh_toan DESC;
GO


/* =====================================================================
   PHẦN 4: DEMO STORED PROCEDURE (Tìm kiếm & Báo cáo Dashboard)
   ===================================================================== */
-- 4.1 Tìm kiếm bài viết có từ khóa "SQL", phân trang 5 bài/trang
EXEC dbo.sp_search_posts
    @keyword = N'SQL',
    @category_id = NULL,
    @status = NULL,
    @page = 1,
    @page_size = 5;
GO

-- 4.2 Lọc bài viết đã khóa (status = 'locked')
EXEC dbo.sp_search_posts
    @keyword = NULL,
    @category_id = NULL,
    @status = N'locked',
    @page = 1,
    @page_size = 10;
GO

-- 4.3 Thống kê Dashboard 6 tháng (trả về 2 bảng kết quả cho Chart.js)
EXEC dbo.sp_get_forum_dashboard_report @months = 6;
GO


/* =====================================================================
   PHẦN 5: DEMO TRIGGER & TRANSACTION + ROLLBACK (an toàn, không đổi DB)
   Bôi đen TOÀN BỘ khối từ BEGIN TRAN đến ROLLBACK rồi bấm F5.
   ===================================================================== */
BEGIN TRAN;

-- Trước khi chuyển bài #1 sang chuyên mục khác
SELECT id, title, category_id FROM dbo.posts WHERE id = 1;
SELECT id, name, post_count FROM dbo.categories WHERE id IN (1, 6);

-- Thực hiện chuyển chuyên mục bằng Stored Procedure + Transaction
EXEC dbo.sp_tx_transfer_post_category
    @post_id = 1,
    @new_category_id = 6,
    @actor_user_id = 1,
    @note = N'Demo chuyển chuyên mục khi báo cáo';

-- Sau khi chuyển: post_count của chuyên mục cũ -1, chuyên mục mới +1 (do Trigger)
SELECT id, title, category_id FROM dbo.posts WHERE id = 1;
SELECT id, name, post_count FROM dbo.categories WHERE id IN (1, 6);
SELECT TOP 3 id, action, target_table, target_id, description FROM dbo.audit_logs ORDER BY id DESC;

ROLLBACK TRAN; -- Hoàn tác để dữ liệu sạch như ban đầu!

-- Kiểm chứng lại sau ROLLBACK
SELECT id, title, category_id FROM dbo.posts WHERE id = 1;
SELECT id, name, post_count FROM dbo.categories WHERE id IN (1, 6);
GO


/* =====================================================================
   PHẦN 6: DEMO CÂY BÌNH LUẬN BẰNG CTE ĐỆ QUY (xem cấu trúc cha -> con)
   ===================================================================== */
WITH CommentTree AS (
    SELECT id, post_id, parent_id, user_id, content, 0 AS cap_do,
           CAST(RIGHT('00000' + CAST(id AS VARCHAR(5)), 5) AS VARCHAR(500)) AS duong_dan
    FROM dbo.comments
    WHERE post_id = 1 AND parent_id IS NULL

    UNION ALL

    SELECT c.id, c.post_id, c.parent_id, c.user_id, c.content, t.cap_do + 1,
           CAST(t.duong_dan + '/' + RIGHT('00000' + CAST(c.id AS VARCHAR(5)), 5) AS VARCHAR(500))
    FROM dbo.comments c
    INNER JOIN CommentTree t ON c.parent_id = t.id
)
SELECT
    t.id,
    REPLICATE(N'  ↳ ', t.cap_do) + t.content AS noi_dung_phan_cap,
    u.name AS nguoi_binh_luan,
    t.cap_do
FROM CommentTree t
JOIN dbo.users u ON u.id = t.user_id
ORDER BY t.duong_dan;
GO


/* =====================================================================
   PHẦN 7: ĐỐI CHIẾU BÀI ĐANG BỊ BÁO CÁO (PENDING)
   ===================================================================== */
SELECT r.id, r.post_id, p.title, u.name AS nguoi_bao_cao, r.reason, r.status, r.created_at
FROM dbo.reports r
LEFT JOIN dbo.posts p ON p.id = r.post_id
JOIN dbo.users u ON u.id = r.reporter_id
ORDER BY CASE WHEN r.status = N'pending' THEN 0 ELSE 1 END, r.id DESC;
GO
