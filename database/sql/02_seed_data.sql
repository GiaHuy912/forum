/* =====================================================================
   HỆ QUẢN TRỊ CSDL - DỰ ÁN: DIỄN ĐÀN SINH VIÊN (FORUM HQT)
   File: 02_seed_data.sql
   Mô tả: Nạp dữ liệu mẫu cho 9 bảng (roles, permissions, role_permissions,
          users, categories, posts, comments, reports, audit_logs).
   Lưu ý: Chạy sau 01_schema_9_tables.sql (và 03_huy_ntg_objects.sql nếu muốn
          trigger tự đồng bộ post_count ngay khi seed; file này cũng cập nhật
          lại post_count & comment_count để an toàn dù chạy theo thứ tự nào).
   Mật khẩu mẫu (bcrypt hash của "password123"):
          $2y$12$UauAglo6ThzaXabKss0yb.Gdh52GCsFTM7SZsEBxR1hH5hSbk9OpS
   ===================================================================== */

USE ForumHQT;
GO

SET NOCOUNT ON;
GO

IF EXISTS (SELECT 1 FROM dbo.posts)
BEGIN
    PRINT N'Dữ liệu mẫu đã tồn tại trong dbo.posts. Bỏ qua nạp lại.';
    RETURN;
END
GO

-- 1. ROLES
INSERT INTO dbo.roles (name, description) VALUES
    (N'admin',     N'Quản trị viên toàn hệ thống'),
    (N'moderator', N'Kiểm duyệt viên bài viết và báo cáo vi phạm'),
    (N'member',    N'Thành viên diễn đàn sinh viên');
GO

-- 2. PERMISSIONS
INSERT INTO dbo.permissions (code, name, description) VALUES
    (N'post.view',              N'Xem bài viết',              N'Xem danh sách và chi tiết bài viết'),
    (N'post.create',            N'Đăng bài viết',             N'Tạo bài viết mới'),
    (N'post.update.own',        N'Sửa bài của mình',          N'Cập nhật bài viết do chính mình đăng'),
    (N'post.delete.any',        N'Xóa mọi bài viết',          N'Xóa bất kỳ bài viết nào'),
    (N'post.transfer_category', N'Chuyển chuyên mục',         N'Chuyển bài viết sang chuyên mục khác'),
    (N'post.lock',              N'Khóa/mở khóa bài viết',     N'Khóa hoặc mở khóa bình luận của bài viết'),
    (N'category.manage',        N'Quản lý chuyên mục',        N'Thêm, sửa, gộp, xóa chuyên mục'),
    (N'user.manage',            N'Quản lý người dùng',        N'Tạo, sửa vai trò, xóa người dùng'),
    (N'report.resolve',         N'Xử lý báo cáo vi phạm',     N'Duyệt hoặc từ chối báo cáo vi phạm'),
    (N'audit.view',             N'Xem nhật ký hệ thống',      N'Tra cứu lịch sử audit_logs');
GO

-- 3. ROLE_PERMISSIONS
INSERT INTO dbo.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM dbo.roles r
CROSS JOIN dbo.permissions p
WHERE r.name = N'admin';

INSERT INTO dbo.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM dbo.roles r
INNER JOIN dbo.permissions p ON p.code IN (
    N'post.view', N'post.create', N'post.update.own',
    N'post.delete.any', N'post.transfer_category', N'post.lock', N'report.resolve'
)
WHERE r.name = N'moderator';

INSERT INTO dbo.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM dbo.roles r
INNER JOIN dbo.permissions p ON p.code IN (
    N'post.view', N'post.create', N'post.update.own'
)
WHERE r.name = N'member';
GO

-- 4. USERS (8 tài khoản khớp với ForumSeeder.php)
DECLARE @adminRoleId INT = (SELECT id FROM dbo.roles WHERE name = N'admin');
DECLARE @modRoleId   INT = (SELECT id FROM dbo.roles WHERE name = N'moderator');
DECLARE @memRoleId   INT = (SELECT id FROM dbo.roles WHERE name = N'member');

INSERT INTO dbo.users (role_id, name, email, password, reputation) VALUES
    (@adminRoleId, N'Quản trị viên',   N'admin@test.com', N'$2y$12$UauAglo6ThzaXabKss0yb.Gdh52GCsFTM7SZsEBxR1hH5hSbk9OpS', 100),
    (@modRoleId,   N'Nguyễn Minh Huy', N'huy@test.com',   N'$2y$12$UauAglo6ThzaXabKss0yb.Gdh52GCsFTM7SZsEBxR1hH5hSbk9OpS', 65),
    (@memRoleId,   N'Trần Thu Hà',     N'ha@test.com',    N'$2y$12$UauAglo6ThzaXabKss0yb.Gdh52GCsFTM7SZsEBxR1hH5hSbk9OpS', 45),
    (@memRoleId,   N'Lê Quốc Bảo',     N'bao@test.com',   N'$2y$12$UauAglo6ThzaXabKss0yb.Gdh52GCsFTM7SZsEBxR1hH5hSbk9OpS', 40),
    (@memRoleId,   N'Phạm Ngọc Anh',   N'anh@test.com',   N'$2y$12$UauAglo6ThzaXabKss0yb.Gdh52GCsFTM7SZsEBxR1hH5hSbk9OpS', 38),
    (@memRoleId,   N'Vũ Đức Thắng',    N'thang@test.com', N'$2y$12$UauAglo6ThzaXabKss0yb.Gdh52GCsFTM7SZsEBxR1hH5hSbk9OpS', 30),
    (@memRoleId,   N'Đỗ Khánh Linh',   N'linh@test.com',  N'$2y$12$UauAglo6ThzaXabKss0yb.Gdh52GCsFTM7SZsEBxR1hH5hSbk9OpS', 28),
    (@memRoleId,   N'Hoàng Gia Khang', N'khang@test.com', N'$2y$12$UauAglo6ThzaXabKss0yb.Gdh52GCsFTM7SZsEBxR1hH5hSbk9OpS', 25);
GO

-- 5. CATEGORIES (5 chuyên mục khớp với ForumSeeder.php)
INSERT INTO dbo.categories (name, description) VALUES
    (N'Học tập',             N'Chia sẻ tài liệu, phương pháp học và kinh nghiệm thi cử.'),
    (N'Đời sống sinh viên',  N'Ký túc xá, nhà trọ, chi tiêu và những chuyện thường ngày.'),
    (N'Công nghệ',           N'Lập trình, thiết bị, phần mềm và xu hướng công nghệ.'),
    (N'Việc làm & Thực tập', N'CV, phỏng vấn, thực tập và định hướng nghề nghiệp.'),
    (N'Giải trí',            N'Phim, nhạc, game, sách và các hoạt động thư giãn.');
GO

-- 6. POSTS (15 bài viết đại diện trên cả 5 chuyên mục, có cả bài active & locked)
DECLARE @c1 INT = (SELECT id FROM dbo.categories WHERE name = N'Học tập');
DECLARE @c2 INT = (SELECT id FROM dbo.categories WHERE name = N'Đời sống sinh viên');
DECLARE @c3 INT = (SELECT id FROM dbo.categories WHERE name = N'Công nghệ');
DECLARE @c4 INT = (SELECT id FROM dbo.categories WHERE name = N'Việc làm & Thực tập');
DECLARE @c5 INT = (SELECT id FROM dbo.categories WHERE name = N'Giải trí');

DECLARE @u1 INT = (SELECT id FROM dbo.users WHERE email = N'admin@test.com');
DECLARE @u2 INT = (SELECT id FROM dbo.users WHERE email = N'huy@test.com');
DECLARE @u3 INT = (SELECT id FROM dbo.users WHERE email = N'ha@test.com');
DECLARE @u4 INT = (SELECT id FROM dbo.users WHERE email = N'bao@test.com');
DECLARE @u5 INT = (SELECT id FROM dbo.users WHERE email = N'anh@test.com');
DECLARE @u6 INT = (SELECT id FROM dbo.users WHERE email = N'thang@test.com');
DECLARE @u7 INT = (SELECT id FROM dbo.users WHERE email = N'linh@test.com');
DECLARE @u8 INT = (SELECT id FROM dbo.users WHERE email = N'khang@test.com');

INSERT INTO dbo.posts (user_id, category_id, title, content, status, created_at, updated_at) VALUES
    (@u2, @c1, N'Cách ôn thi cuối kỳ hiệu quả trong 2 tuần',
        N'Mình chia 2 tuần ôn thi thành 3 giai đoạn: tuần đầu hệ thống lý thuyết, 4 ngày tiếp theo làm đề cũ, các ngày cuối chỉ xem lại lỗi hay sai. Quan trọng nhất là luyện đề đúng thời gian thi.',
        N'active', DATEADD(DAY, -15, SYSDATETIME()), DATEADD(DAY, -15, SYSDATETIME())),
    (@u3, @c1, N'Review môn Hệ quản trị CSDL: cần nắm gì?',
        N'Môn Hệ quản trị CSDL tập trung vào phân quyền bảo mật, View, Stored Procedure, Function, Trigger và Transaction trên SQL Server. Nên thực hành viết kịch bản test ROLLBACK kỹ.',
        N'active', DATEADD(DAY, -13, SYSDATETIME()), DATEADD(DAY, -13, SYSDATETIME())),
    (@u4, @c1, N'Xin tài liệu môn Giải tích 1 (có đáp án)',
        N'Mình đang cần đề thi các năm trước và bài tập chương giới hạn, đạo hàm, tích phân. Bạn nào có PDF lời giải chi tiết chia sẻ giúp mình với.',
        N'active', DATEADD(DAY, -11, SYSDATETIME()), DATEADD(DAY, -11, SYSDATETIME())),
    (@u5, @c1, N'Phương pháp Pomodoro có thật sự hiệu quả?',
        N'Học môn ghi nhớ thì 25/5 rất ổn, nhưng khi làm bài tập lớn cần tập trung sâu thì mình chuyển sang 50/10 thấy đỡ bị ngắt mạch hơn.',
        N'active', DATEADD(DAY, -9, SYSDATETIME()), DATEADD(DAY, -9, SYSDATETIME())),

    (@u6, @c2, N'Review ký túc xá khu B: có đáng ở không?',
        N'Ưu điểm là gần giảng đường, chi phí thấp, an ninh ổn. Nhược điểm là giờ giới nghiêm và phòng đông nên hơi ồn vào mùa thi.',
        N'active', DATEADD(DAY, -12, SYSDATETIME()), DATEADD(DAY, -12, SYSDATETIME())),
    (@u7, @c2, N'Mẹo quản lý chi tiêu 3 triệu/tháng cho sinh viên',
        N'Ghi chép mọi khoản chi, tự nấu ăn bữa tối và đặt giới hạn giải trí cố định mỗi tuần giúp mình không bị cháy túi cuối tháng.',
        N'active', DATEADD(DAY, -10, SYSDATETIME()), DATEADD(DAY, -10, SYSDATETIME())),
    (@u8, @c2, N'Có nên tham gia câu lạc bộ từ năm nhất?',
        N'Nên chọn 1-2 CLB đúng định hướng để rèn kỹ năng mềm và kết bạn, nhưng đừng ôm đồm quá nhiều kẻo ảnh hưởng điểm số.',
        N'locked', DATEADD(DAY, -8, SYSDATETIME()), DATEADD(DAY, -7, SYSDATETIME())),

    (@u2, @c3, N'Tối ưu truy vấn SQL Server với Index và OFFSET/FETCH',
        N'Khi làm phân trang dữ liệu lớn trên SQL Server, kết hợp Nonclustered Index có INCLUDE column và OFFSET/FETCH giúp tăng tốc rõ rệt.',
        N'active', DATEADD(DAY, -7, SYSDATETIME()), DATEADD(DAY, -7, SYSDATETIME())),
    (@u4, @c3, N'Git cơ bản đủ dùng cho làm việc nhóm đồ án',
        N'Chỉ cần nắm chắc git status, add, commit, push, pull, branch và merge. Mỗi tính năng tạo một nhánh riêng để dễ review và hạn chế xung đột.',
        N'active', DATEADD(DAY, -6, SYSDATETIME()), DATEADD(DAY, -6, SYSDATETIME())),
    (@u6, @c3, N'So sánh Trigger AFTER và INSTEAD OF trong SQL Server',
        N'Trigger AFTER chạy sau khi dữ liệu đã thay đổi (hợp đồng bộ đếm hoặc ghi log). INSTEAD OF chạy thay thế thao tác gốc (hợp chặn xóa dữ liệu quan trọng).',
        N'active', DATEADD(DAY, -5, SYSDATETIME()), DATEADD(DAY, -5, SYSDATETIME())),

    (@u3, @c4, N'Kinh nghiệm viết CV thực tập ngành CNTT cho sinh viên năm 3',
        N'Tập trung vào dự án thực tế đã làm, ghi rõ công nghệ và kết quả cụ thể. CV nên gọn trong 1 trang PDF.',
        N'active', DATEADD(DAY, -4, SYSDATETIME()), DATEADD(DAY, -4, SYSDATETIME())),
    (@u5, @c4, N'Những câu hỏi phỏng vấn SQL hay gặp khi xin thực tập',
        N'Nhà tuyển dụng rất hay hỏi phân biệt INNER/LEFT JOIN, GROUP BY với HAVING, Transaction ACID, Clustered vs Nonclustered Index.',
        N'active', DATEADD(DAY, -3, SYSDATETIME()), DATEADD(DAY, -3, SYSDATETIME())),
    (@u1, @c4, N'Thông báo ngày hội việc làm CNTT học kỳ này',
        N'Hơn 20 doanh nghiệp sẽ có mặt tại hội trường chính. Các bạn mang sẵn CV in hoặc bản PDF để ứng tuyển trực tiếp.',
        N'active', DATEADD(DAY, -2, SYSDATETIME()), DATEADD(DAY, -2, SYSDATETIME())),

    (@u7, @c5, N'Gợi ý board game dễ chơi cho nhóm 4-6 người cuối tuần',
        N'Codenames, Splendor và Avalon đều dễ học luật trong 10 phút và rất vui khi chơi cùng nhóm bạn.',
        N'active', DATEADD(DAY, -2, SYSDATETIME()), DATEADD(DAY, -2, SYSDATETIME())),
    (@u8, @c5, N'Top địa điểm cà phê yên tĩnh phù hợp chạy deadline',
        N'Các quán có ổ cắm nhiều, ánh sáng tốt và nhạc nhẹ quanh khu vực trường là lựa chọn lý tưởng khi ôn thi nhóm.',
        N'active', DATEADD(DAY, -1, SYSDATETIME()), DATEADD(DAY, -1, SYSDATETIME()));
GO

-- 7. COMMENTS (có cả bình luận cha và reply lồng nhau)
DECLARE @p1 INT = (SELECT MIN(id) FROM dbo.posts);
DECLARE @p2 INT = @p1 + 1;
DECLARE @p3 INT = @p1 + 2;
DECLARE @p4 INT = @p1 + 3;
DECLARE @p5 INT = @p1 + 4;
DECLARE @p6 INT = @p1 + 5;
DECLARE @p8 INT = @p1 + 7;
DECLARE @p9 INT = @p1 + 8;
DECLARE @p10 INT = @p1 + 9;
DECLARE @p11 INT = @p1 + 10;
DECLARE @p12 INT = @p1 + 11;
DECLARE @p13 INT = @p1 + 12;
DECLARE @p14 INT = @p1 + 13;
DECLARE @p15 INT = @p1 + 14;

DECLARE @u1 INT = (SELECT id FROM dbo.users WHERE email = N'admin@test.com');
DECLARE @u2 INT = (SELECT id FROM dbo.users WHERE email = N'huy@test.com');
DECLARE @u3 INT = (SELECT id FROM dbo.users WHERE email = N'ha@test.com');
DECLARE @u4 INT = (SELECT id FROM dbo.users WHERE email = N'bao@test.com');
DECLARE @u5 INT = (SELECT id FROM dbo.users WHERE email = N'anh@test.com');
DECLARE @u6 INT = (SELECT id FROM dbo.users WHERE email = N'thang@test.com');
DECLARE @u7 INT = (SELECT id FROM dbo.users WHERE email = N'linh@test.com');
DECLARE @u8 INT = (SELECT id FROM dbo.users WHERE email = N'khang@test.com');

INSERT INTO dbo.comments (post_id, user_id, parent_id, content) VALUES
    (@p1, @u3, NULL, N'Cảm ơn bạn, mình áp dụng cách làm đề đúng giờ thấy cải thiện điểm rõ.'),
    (@p1, @u4, NULL, N'Tuần cuối mình chỉ ôn lại các câu từng làm sai là đủ nhớ lâu.');
DECLARE @parentCmt1 INT = SCOPE_IDENTITY();

INSERT INTO dbo.comments (post_id, user_id, parent_id, content) VALUES
    (@p1, @u2, @parentCmt1, N'Chuẩn rồi bạn, tập trung vào phần hay sai tiết kiệm thời gian lắm.'),
    (@p2, @u5, NULL, N'Nhớ thêm ví dụ minh họa ROLLBACK khi demo Transaction nha.'),
    (@p2, @u2, NULL, N'Đúng rồi, dùng UPDLOCK/HOLDLOCK tránh xung đột đồng thời luôn.'),
    (@p8, @u4, NULL, N'Bài viết về OFFSET/FETCH rất đúng thứ nhóm mình đang cần cho SP tìm kiếm.');

-- Bình luận bổ sung cho các bài active còn lại (trừ bài #7 đang locked)
INSERT INTO dbo.comments (post_id, user_id, parent_id, content) VALUES
    (@p3, @u6, NULL, N'Mình có bộ đề Giải tích 1 từ 2022-2025 kèm lời giải tay, bạn inbox mình gửi nhé.'),
    (@p3, @u7, NULL, N'Cho mình xin ké với ạ, phần tích phân suy rộng mình vẫn hay nhầm.'),

    (@p4, @u2, NULL, N'Với môn lập trình mình dùng 50/10 thay vì 25/5, đỡ bị ngắt mạch suy nghĩ hơn nhiều.'),
    (@p4, @u3, NULL, N'Còn học lý thuyết cần nhớ nhanh thì 25/5 vẫn là chân ái.'),

    (@p5, @u8, NULL, N'Khu B gần giảng đường nhất rồi, mỗi tội giờ cao điểm hơi đông.'),

    (@p6, @u5, NULL, N'Tự nấu ăn với mua đồ theo tuần tiết kiệm được gần 600k/tháng đó bạn.'),

    (@p9, @u3, NULL, N'Nhóm mình quy ước mỗi PR phải có ít nhất 1 bạn review trước khi merge vào main.'),
    (@p10, @u4, NULL, N'Ví dụ đồng bộ post_count rất hợp dùng AFTER TRIGGER, còn INSTEAD OF hợp chặn xóa cứng.');

INSERT INTO dbo.comments (post_id, user_id, parent_id, content) VALUES
    (@p11, @u2, NULL, N'Nên đưa link GitHub có README rõ ràng và ảnh chụp giao diện dự án.'),
    (@p12, @u7, NULL, N'Đợt mình phỏng vấn còn bị hỏi thêm sự khác nhau giữa DELETE và TRUNCATE.'),
    (@p13, @u6, NULL, N'Cảm ơn admin đã thông báo, mình sẽ in sẵn 5 bản CV mang đi.'),
    (@p14, @u5, NULL, N'Splendor chơi siêu cuốn, nhóm mình đánh suốt không chán.'),
    (@p15, @u3, NULL, N'Quán cuối ngõ gần thư viện yên tĩnh, wifi mạnh mà giá nước ổn áp lắm.');
DECLARE @parentCmt15 INT = SCOPE_IDENTITY();

INSERT INTO dbo.comments (post_id, user_id, parent_id, content) VALUES
    (@p15, @u8, @parentCmt15, N'Chuẩn luôn, tối qua mình ngồi chạy deadline ở đó tới 22h.');
GO

-- 8. REPORTS
DECLARE @u6 INT = (SELECT id FROM dbo.users WHERE email = N'thang@test.com');
DECLARE @pLocked INT = (SELECT TOP 1 id FROM dbo.posts WHERE status = N'locked');
DECLARE @u1 INT = (SELECT id FROM dbo.users WHERE email = N'admin@test.com');

INSERT INTO dbo.reports (post_id, reporter_id, reason, status, resolved_by, resolved_at) VALUES
    (@pLocked, @u6, N'Thảo luận đi lệch chủ đề, đề nghị khóa bài.', N'resolved', @u1, DATEADD(DAY, -7, SYSDATETIME()));
GO

-- 9. AUDIT_LOGS
DECLARE @adminId INT = (SELECT id FROM dbo.users WHERE email = N'admin@test.com');
INSERT INTO dbo.audit_logs (user_id, action, target_table, target_id, old_value, new_value, description) VALUES
    (@adminId, N'INIT_SEED', N'posts', NULL, NULL, N'15 posts seeded', N'Khởi tạo dữ liệu mẫu hệ thống diễn đàn ForumHQT.');
GO

-- Đồng bộ lại cột đếm đề phòng trigger chưa được tạo trước khi seed
UPDATE c
SET c.post_count = ISNULL(p.cnt, 0)
FROM dbo.categories c
LEFT JOIN (
    SELECT category_id, COUNT(*) AS cnt
    FROM dbo.posts
    WHERE category_id IS NOT NULL
    GROUP BY category_id
) p ON p.category_id = c.id;

UPDATE po
SET po.comment_count = ISNULL(cm.cnt, 0)
FROM dbo.posts po
LEFT JOIN (
    SELECT post_id, COUNT(*) AS cnt
    FROM dbo.comments
    GROUP BY post_id
) cm ON cm.post_id = po.id;
GO

PRINT N'Đã nạp xong dữ liệu mẫu cho ForumHQT.';
GO
