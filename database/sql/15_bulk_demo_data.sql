/* =====================================================================
   HỆ QUẢN TRỊ CSDL - DỰ ÁN: DIỄN ĐÀN SINH VIÊN (FORUM HQT)
   File: 15_bulk_demo_data.sql
   Mô tả: Nạp bổ sung dữ liệu mẫu phong phú cho báo cáo/demo HQTCSDL.
          An toàn khi chạy lại (không xóa dữ liệu cũ, tự bỏ qua nếu đã nạp).
          - +12 sinh viên (tổng ~20 user)
          - +3 chuyên mục mới (tổng 8 chuyên mục)
          - +35 bài viết trải đều 6 tháng gần đây (tổng 50 bài, đủ active/locked/hidden)
          - +65 bình luận (có cả reply lồng nhau 2-3 cấp)
          - +10 báo cáo vi phạm (pending / resolved / rejected)
          - +12 nhật ký audit_logs
   Mật khẩu chung cho tất cả tài khoản mẫu: password123
   ===================================================================== */

USE ForumHQT;
GO

SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- Kiểm tra tránh nạp trùng
IF (SELECT COUNT(*) FROM dbo.posts) >= 45
BEGIN
    PRINT N'Dữ liệu mẫu mở rộng đã được nạp trước đó. Bỏ qua.';
    RETURN;
END
GO

DECLARE @pwHash NVARCHAR(255) = N'$2y$12$UauAglo6ThzaXabKss0yb.Gdh52GCsFTM7SZsEBxR1hH5hSbk9OpS';
DECLARE @adminRoleId INT = (SELECT id FROM dbo.roles WHERE name = N'admin');
DECLARE @modRoleId   INT = (SELECT id FROM dbo.roles WHERE name = N'moderator');
DECLARE @memRoleId   INT = (SELECT id FROM dbo.roles WHERE name = N'member');

-- 1. THÊM 12 NGƯỜI DÙNG MỚI
INSERT INTO dbo.users (role_id, name, email, password, reputation, is_active, created_at, updated_at)
SELECT v.role_id, v.name, v.email, @pwHash, v.rep, 1, DATEADD(DAY, -v.days_ago, SYSDATETIME()), DATEADD(DAY, -v.days_ago, SYSDATETIME())
FROM (VALUES
    (@modRoleId, N'Ngô Minh Tuấn',    N'tuan@test.com',   78, 150),
    (@memRoleId, N'Bùi Phương Thảo',  N'thao@test.com',   52, 140),
    (@memRoleId, N'Đặng Quang Minh',  N'minh@test.com',   44, 130),
    (@memRoleId, N'Võ Hải Yến',       N'yen@test.com',    61, 125),
    (@memRoleId, N'Dương Trung Kiên', N'kien@test.com',   35, 118),
    (@memRoleId, N'Lý Thanh Trúc',    N'truc@test.com',   49, 110),
    (@memRoleId, N'Trương Hoàng Nam', N'nam@test.com',    33, 102),
    (@memRoleId, N'Mai Bảo Châu',     N'chau@test.com',   57, 95),
    (@memRoleId, N'Phan Đức Duy',     N'duy@test.com',    29, 88),
    (@memRoleId, N'Hồ Ngọc Hân',      N'han@test.com',    41, 80),
    (@memRoleId, N'Lâm Gia Bảo',      N'giabao@test.com', 22, 70),
    (@memRoleId, N'Nguyễn Thảo Vy',   N'vy@test.com',     37, 60)
) AS v(role_id, name, email, rep, days_ago)
WHERE NOT EXISTS (SELECT 1 FROM dbo.users u WHERE u.email = v.email);

-- 2. THÊM 3 CHUYÊN MỤC MỚI
INSERT INTO dbo.categories (name, description)
SELECT v.name, v.description
FROM (VALUES
    (N'Cơ sở dữ liệu', N'SQL Server, ERD, chuẩn hóa dữ liệu, Trigger, Stored Procedure và Transaction.'),
    (N'Lập trình Web', N'HTML, CSS, JavaScript, PHP/Laravel, REST API và triển khai ứng dụng.'),
    (N'Ngoại ngữ',     N'IELTS, TOEIC, tiếng Anh giao tiếp và tài liệu luyện thi.')
) AS v(name, description)
WHERE NOT EXISTS (SELECT 1 FROM dbo.categories c WHERE c.name = v.name);

-- 3. LẤY ID CHUYÊN MỤC & NGƯỜI DÙNG
DECLARE @c1 INT = (SELECT id FROM dbo.categories WHERE name = N'Học tập');
DECLARE @c2 INT = (SELECT id FROM dbo.categories WHERE name = N'Đời sống sinh viên');
DECLARE @c3 INT = (SELECT id FROM dbo.categories WHERE name = N'Công nghệ');
DECLARE @c4 INT = (SELECT id FROM dbo.categories WHERE name = N'Việc làm & Thực tập');
DECLARE @c5 INT = (SELECT id FROM dbo.categories WHERE name = N'Giải trí');
DECLARE @c6 INT = (SELECT id FROM dbo.categories WHERE name = N'Cơ sở dữ liệu');
DECLARE @c7 INT = (SELECT id FROM dbo.categories WHERE name = N'Lập trình Web');
DECLARE @c8 INT = (SELECT id FROM dbo.categories WHERE name = N'Ngoại ngữ');

DECLARE @uAdmin INT = (SELECT id FROM dbo.users WHERE email = N'admin@test.com');
DECLARE @uHuy   INT = (SELECT id FROM dbo.users WHERE email = N'huy@test.com');
DECLARE @uHa    INT = (SELECT id FROM dbo.users WHERE email = N'ha@test.com');
DECLARE @uBao   INT = (SELECT id FROM dbo.users WHERE email = N'bao@test.com');
DECLARE @uAnh   INT = (SELECT id FROM dbo.users WHERE email = N'anh@test.com');
DECLARE @uThang INT = (SELECT id FROM dbo.users WHERE email = N'thang@test.com');
DECLARE @uLinh  INT = (SELECT id FROM dbo.users WHERE email = N'linh@test.com');
DECLARE @uKhang INT = (SELECT id FROM dbo.users WHERE email = N'khang@test.com');
DECLARE @uTuan  INT = (SELECT id FROM dbo.users WHERE email = N'tuan@test.com');
DECLARE @uThao  INT = (SELECT id FROM dbo.users WHERE email = N'thao@test.com');
DECLARE @uMinh  INT = (SELECT id FROM dbo.users WHERE email = N'minh@test.com');
DECLARE @uYen   INT = (SELECT id FROM dbo.users WHERE email = N'yen@test.com');
DECLARE @uKien  INT = (SELECT id FROM dbo.users WHERE email = N'kien@test.com');
DECLARE @uTruc  INT = (SELECT id FROM dbo.users WHERE email = N'truc@test.com');
DECLARE @uNam   INT = (SELECT id FROM dbo.users WHERE email = N'nam@test.com');
DECLARE @uChau  INT = (SELECT id FROM dbo.users WHERE email = N'chau@test.com');
DECLARE @uDuy   INT = (SELECT id FROM dbo.users WHERE email = N'duy@test.com');
DECLARE @uHan   INT = (SELECT id FROM dbo.users WHERE email = N'han@test.com');
DECLARE @uGBao  INT = (SELECT id FROM dbo.users WHERE email = N'giabao@test.com');
DECLARE @uVy    INT = (SELECT id FROM dbo.users WHERE email = N'vy@test.com');

-- 4. THÊM 35 BÀI VIẾT TRẢI ĐỀU 6 THÁNG GẦN ĐÂY
INSERT INTO dbo.posts (user_id, category_id, title, content, status, created_at, updated_at) VALUES
    -- Tháng -5
    (@uTuan,  @c6, N'Tổng hợp kiến thức chuẩn hóa 1NF, 2NF, 3NF và BCNF',
        N'Chuẩn hóa giúp giảm dư thừa dữ liệu và tránh dị thường thêm/sửa/xóa. Mình tóm tắt quy tắc nhận diện nhanh từng dạng chuẩn kèm ví dụ bảng sinh viên - môn học để các bạn dễ ôn thi.',
        N'active', DATEADD(DAY, -162, SYSDATETIME()), DATEADD(DAY, -162, SYSDATETIME())),
    (@uThao,  @c8, N'Lộ trình tự học TOEIC từ 450 lên 750 trong 4 tháng',
        N'Tháng đầu tập trung ngữ pháp nền tảng và từ vựng chủ đề văn phòng. Hai tháng tiếp theo luyện ETS Part 5-6-7 mỗi ngày. Tháng cuối bấm giờ full test 2 đề/tuần.',
        N'active', DATEADD(DAY, -155, SYSDATETIME()), DATEADD(DAY, -155, SYSDATETIME())),
    (@uMinh,  @c1, N'Kinh nghiệm học môn Cấu trúc dữ liệu & Giải thuật',
        N'Đừng học thuộc code. Hãy vẽ sơ đồ cây, ngăn xếp, hàng đợi ra giấy rồi tự trace từng bước lặp. Mỗi ngày giải 2 bài cơ bản trên LeetCode là đủ vững.',
        N'active', DATEADD(DAY, -150, SYSDATETIME()), DATEADD(DAY, -150, SYSDATETIME())),
    (@uYen,   @c7, N'So sánh Laravel Eloquent ORM và Query Builder',
        N'Eloquent tiện cho CRUD và quan hệ model, còn Query Builder hoặc raw SQL rất phù hợp khi cần gọi Stored Procedure, CTE hay tối ưu truy vấn báo cáo lớn.',
        N'active', DATEADD(DAY, -145, SYSDATETIME()), DATEADD(DAY, -145, SYSDATETIME())),
    (@uKien,  @c2, N'Mẹo giữ sức khỏe mùa chạy đồ án cuối kỳ',
        N'Ngủ đủ ít nhất 6 tiếng, uống đủ nước và đứng dậy giãn cơ sau mỗi 45 phút ngồi máy. Thức trắng cả tuần không làm code chạy nhanh hơn đâu.',
        N'active', DATEADD(DAY, -140, SYSDATETIME()), DATEADD(DAY, -140, SYSDATETIME())),

    -- Tháng -4
    (@uTruc,  @c6, N'Khi nào nên dùng Clustered Index vs Nonclustered Index?',
        N'Mỗi bảng chỉ có một Clustered Index (thường là PK). Nonclustered Index tạo thêm cấu trúc tra cứu riêng, rất hữu ích với cột hay nằm trong WHERE, JOIN hoặc ORDER BY.',
        N'active', DATEADD(DAY, -132, SYSDATETIME()), DATEADD(DAY, -132, SYSDATETIME())),
    (@uNam,   @c3, N'Cài đặt WSL2 + Docker trên Windows cho sinh viên CNTT',
        N'Mình viết lại các bước cấu hình nhanh WSL2, Docker Desktop và VS Code Remote để các bạn chạy môi trường Linux gọn nhẹ mà không phải cài máy ảo nặng.',
        N'active', DATEADD(DAY, -126, SYSDATETIME()), DATEADD(DAY, -126, SYSDATETIME())),
    (@uChau,  @c4, N'Checklist chuẩn bị trước khi phỏng vấn thực tập Backend',
        N'Nắm chắc HTTP method/status code, OOP 4 tính chất, SQL JOIN + GROUP BY + Index, Git cơ bản và hiểu rõ từng dòng code trong đồ án ghi trong CV.',
        N'active', DATEADD(DAY, -120, SYSDATETIME()), DATEADD(DAY, -120, SYSDATETIME())),
    (@uDuy,   @c5, N'Review 5 cuốn sách nên đọc trước khi ra trường',
        N'Clean Code, Tuổi trẻ đáng giá bao nhiêu, Atomic Habits, Đắc Nhân Tâm và Designing Data-Intensive Applications (đọc dần từ năm 3-4).',
        N'active', DATEADD(DAY, -114, SYSDATETIME()), DATEADD(DAY, -114, SYSDATETIME())),
    (@uHan,   @c8, N'Cách luyện nghe tiếng Anh mỗi ngày không bị chán',
        N'Nghe podcast 10 phút lúc ăn sáng hoặc xem video công nghệ bật phụ đề tiếng Anh. Quan trọng là đều đặn mỗi ngày thay vì dồn 3 tiếng cuối tuần.',
        N'active', DATEADD(DAY, -108, SYSDATETIME()), DATEADD(DAY, -108, SYSDATETIME())),

    -- Tháng -3
    (@uGBao,  @c1, N'Cách trình bày sơ đồ ERD rõ ràng trong báo cáo BTL',
        N'Luôn ghi rõ PK, FK, kiểu dữ liệu chính và bản số quan hệ (1-1, 1-n, n-n). Không để đường nối chồng chéo nhau và nhớ tách bảng trung gian cho quan hệ nhiều-nhiều.',
        N'active', DATEADD(DAY, -98, SYSDATETIME()), DATEADD(DAY, -98, SYSDATETIME())),
    (@uVy,    @c6, N'Giải thích dễ hiểu 4 mức cô lập Transaction trong SQL Server',
        N'READ UNCOMMITTED, READ COMMITTED (mặc định), REPEATABLE READ và SERIALIZABLE giải quyết dần các lỗi dirty read, non-repeatable read và phantom read.',
        N'active', DATEADD(DAY, -93, SYSDATETIME()), DATEADD(DAY, -93, SYSDATETIME())),
    (@uHuy,   @c7, N'Hướng dẫn kết nối Laravel 12 với SQL Server trên Windows',
        N'Cần cài PHP extension sqlsrv/pdo_sqlsrv đúng phiên bản PHP (TS/NTS, x64), bật encrypt và trust_server_certificate khi kết nối SQLEXPRESS cục bộ.',
        N'active', DATEADD(DAY, -88, SYSDATETIME()), DATEADD(DAY, -88, SYSDATETIME())),
    (@uHa,    @c2, N'Nên mua laptop mới hay cũ cho sinh viên ngành phần mềm?',
        N'Ưu tiên RAM tối thiểu 16GB, SSD 512GB, màn hình Full HD dịu mắt. Laptop doanh nhân cũ dòng ThinkPad hoặc Latitude thường rất bền trong tầm giá.',
        N'active', DATEADD(DAY, -82, SYSDATETIME()), DATEADD(DAY, -82, SYSDATETIME())),
    (@uBao,   @c3, N'Những phím tắt VS Code giúp code nhanh gấp đôi',
        N'Ctrl+P tìm file nhanh, Ctrl+Shift+F tìm toàn project, Ctrl+D chọn nhiều từ giống nhau, Alt+Shift+↓ nhân bản dòng và Ctrl+` bật terminal.',
        N'active', DATEADD(DAY, -76, SYSDATETIME()), DATEADD(DAY, -76, SYSDATETIME())),
    (@uAnh,   @c4, N'Thắc mắc: Nên đi thực tập từ năm 3 hay chờ năm 4?',
        N'Nếu đã vững kiến thức nền và có 1-2 project cá nhân thì cuối năm 3 đi thực tập rất lợi thế, vừa học môi trường thật vừa dễ có định hướng đồ án.',
        N'locked', DATEADD(DAY, -70, SYSDATETIME()), DATEADD(DAY, -70, SYSDATETIME())),

    -- Tháng -2
    (@uThang, @c6, N'Dùng CTE đệ quy trong SQL Server để truy vấn cây bình luận',
        N'Với dữ liệu phân cấp như bình luận cha - con (parent_id), Recursive CTE giúp duyệt toàn bộ nhánh con để hiển thị hoặc xóa an toàn trong Transaction.',
        N'active', DATEADD(DAY, -62, SYSDATETIME()), DATEADD(DAY, -62, SYSDATETIME())),
    (@uLinh,  @c7, N'Tối ưu hiệu năng Blade view và tránh lỗi N+1 trong Laravel',
        N'Luôn dùng with() để eager load quan hệ (ví dụ Post::with([user, category])) thay vì để vòng lặp foreach gọi query lặp lại từng dòng.',
        N'active', DATEADD(DAY, -57, SYSDATETIME()), DATEADD(DAY, -57, SYSDATETIME())),
    (@uKhang, @c5, N'Rủ lập team đánh giải Liên Quân / Valorant khoa CNTT',
        N'Cuối tháng này khoa có giải giao lưu. Mình cần thêm 2 bạn chơi vui vẻ, có tinh thần đồng đội, tối rảnh luyện chung 1-2 trận.',
        N'active', DATEADD(DAY, -52, SYSDATETIME()), DATEADD(DAY, -52, SYSDATETIME())),
    (@uTuan,  @c6, N'So sánh Stored Procedure và View khi làm báo cáo thống kê',
        N'View phù hợp đóng gói câu SELECT cố định, tái sử dụng nhanh. Stored Procedure mạnh hơn vì nhận tham số, xử lý logic IF/TRY-CATCH và trả nhiều result set.',
        N'active', DATEADD(DAY, -48, SYSDATETIME()), DATEADD(DAY, -48, SYSDATETIME())),
    (@uThao,  @c8, N'Tổng hợp 10 kênh YouTube luyện Speaking & Listening miễn phí',
        N'BBC Learning English, TED-Ed, English with Lucy và Rachel''s English rất dễ nghe, phát âm chuẩn và có phụ đề rõ ràng.',
        N'active', DATEADD(DAY, -44, SYSDATETIME()), DATEADD(DAY, -44, SYSDATETIME())),
    (@uMinh,  @c3, N'AI coding assistant có thay thế lập trình viên junior không?',
        N'Công cụ AI hỗ trợ viết boilerplate và giải thích lỗi rất nhanh, nhưng tư duy thiết kế hệ thống, hiểu nghiệp vụ và kiểm thử vẫn cần con người làm chủ.',
        N'locked', DATEADD(DAY, -39, SYSDATETIME()), DATEADD(DAY, -39, SYSDATETIME())),

    -- Tháng -1
    (@uYen,   @c7, N'Tìm hiểu CSRF, XSS và SQL Injection cho người mới',
        N'Ba lỗ hổng kinh điển nhất trong web: dùng Prepared Statement/ORM để chống SQLi, escape output {{ }} để chống XSS và @csrf token cho mọi form POST/PUT/DELETE.',
        N'active', DATEADD(DAY, -34, SYSDATETIME()), DATEADD(DAY, -34, SYSDATETIME())),
    (@uKien,  @c1, N'Chia sẻ template Excel theo dõi deadline và điểm tích lũy GPA',
        N'Mình tự làm bảng tính công thức tự quy đổi thang điểm 10 sang hệ 4 và cảnh báo môn sắp tới hạn nộp báo cáo.',
        N'active', DATEADD(DAY, -29, SYSDATETIME()), DATEADD(DAY, -29, SYSDATETIME())),
    (@uTruc,  @c6, N'Phân quyền RBAC trong SQL Server bằng Role, GRANT và DENY',
        N'Tạo database role riêng (admin, moderator, member), cấp quyền tối thiểu theo nguyên tắc Least Privilege và kiểm tra bằng EXECUTE AS USER để chứng minh DENY thắng GRANT.',
        N'active', DATEADD(DAY, -25, SYSDATETIME()), DATEADD(DAY, -25, SYSDATETIME())),
    (@uNam,   @c2, N'Tìm bạn ở ghép gần cổng sau trường, phòng có máy lạnh',
        N'Phòng 30m2 thoáng mát, giờ giấc tự do, để xe miễn phí, chia đôi tiền phòng 1,6 triệu/người/tháng. Ưu tiên bạn gọn gàng, không hút thuốc.',
        N'active', DATEADD(DAY, -22, SYSDATETIME()), DATEADD(DAY, -22, SYSDATETIME())),
    (@uChau,  @c4, N'Kinh nghiệm viết mục Dự án trong CV khi chưa có kinh nghiệm đi làm',
        N'Ghi rõ vai trò của bạn trong nhóm, số bảng/API đã xây dựng, kỹ thuật nổi bật (Transaction, Index, RBAC) và link demo hoặc GitHub.',
        N'active', DATEADD(DAY, -19, SYSDATETIME()), DATEADD(DAY, -19, SYSDATETIME())),
    (@uDuy,   @c5, N'Review phim ngắn và nhạc lofi giúp tập trung khi ôn thi',
        N'Mình thường bật playlist nhạc không lời 60-70 BPM khi làm SQL và viết báo cáo, đỡ xao nhãng hơn hẳn nhạc có lời.',
        N'active', DATEADD(DAY, -16, SYSDATETIME()), DATEADD(DAY, -16, SYSDATETIME())),

    -- Tháng hiện tại
    (@uHan,   @c8, N'Cách viết email xin thực tập bằng tiếng Anh chuyên nghiệp',
        N'Tiêu đề ngắn gọn ghi rõ vị trí ứng tuyển, mở đầu nêu trường/chuyên ngành, thân bài tóm tắt 2 kỹ năng phù hợp và đính kèm CV định dạng PDF đặt tên chuẩn.',
        N'active', DATEADD(DAY, -13, SYSDATETIME()), DATEADD(DAY, -13, SYSDATETIME())),
    (@uGBao,  @c3, N'Bài quảng cáo spam khóa học làm giàu siêu tốc (đã bị ẩn)',
        N'Nội dung quảng cáo không phù hợp nội quy diễn đàn sinh viên, đã được kiểm duyệt viên chuyển sang trạng thái hidden để lưu vết xử lý.',
        N'hidden', DATEADD(DAY, -11, SYSDATETIME()), DATEADD(DAY, -11, SYSDATETIME())),
    (@uVy,    @c6, N'Hướng dẫn backup và restore database ForumHQT trong SSMS',
        N'Chuột phải vào ForumHQT -> Tasks -> Back Up để xuất file .bak trước khi bảo vệ đồ án. Nhớ thử Restore trên database phụ để chắc chắn file sao lưu không lỗi.',
        N'active', DATEADD(DAY, -9, SYSDATETIME()), DATEADD(DAY, -9, SYSDATETIME())),
    (@uHuy,   @c6, N'Dùng SESSION_CONTEXT để truyền user đang thao tác xuống Trigger',
        N'Trong SQL Server, sp_set_session_context giúp lưu actor_user_id cho kết nối hiện tại để Trigger ghi chính xác ai là người sửa hoặc xóa dữ liệu vào audit_logs.',
        N'active', DATEADD(DAY, -6, SYSDATETIME()), DATEADD(DAY, -6, SYSDATETIME())),
    (@uHa,    @c7, N'Thiết kế biểu đồ thống kê diễn đàn bằng Chart.js + Stored Proc',
        N'Stored Procedure trả về 2 result set (thống kê theo chuyên mục và theo 6 tháng gần nhất), PHP đọc bằng nextRowset() rồi đẩy thẳng vào Chart.js.',
        N'active', DATEADD(DAY, -4, SYSDATETIME()), DATEADD(DAY, -4, SYSDATETIME())),
    (@uBao,   @c1, N'Checklist cuối cùng trước buổi bảo vệ BTL Hệ quản trị CSDL',
        N'Chuẩn bị sẵn kịch bản demo: mở song song SSMS và Web, demo View/Function/SP/Trigger/Transaction/ROLLBACK, đối chiếu số liệu đếm và kiểm tra tài khoản phân quyền.',
        N'active', DATEADD(DAY, -2, SYSDATETIME()), DATEADD(DAY, -2, SYSDATETIME())),
    (@uAdmin, @c1, N'Thông báo lịch bảo vệ đồ án Hệ quản trị CSDL học kỳ này',
        N'Các nhóm chuẩn bị slide báo cáo, ERD 9 bảng, script SQL đầy đủ chú thích và bản web chạy trực tiếp trên SQL Server ForumHQT. Chúc các bạn bảo vệ thật tốt!',
        N'active', DATEADD(HOUR, -12, SYSDATETIME()), DATEADD(HOUR, -12, SYSDATETIME()));

-- 5. THÊM BÌNH LUẬN MẪU (CÓ REPLY LỒNG NHAU) CHO CÁC BÀI MỚI
DECLARE @pid INT;
DECLARE @cid INT;

-- Helper chèn nhanh theo tiêu đề bài viết
-- Bài chuẩn hóa
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Tổng hợp kiến thức chuẩn hóa%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uHuy, NULL, N'Ví dụ bảng tách 3NF rõ ràng lắm bạn, lưu lại ôn thi cuối kỳ!', DATEADD(DAY, -160, SYSDATETIME()), DATEADD(DAY, -160, SYSDATETIME()));
    SET @cid = SCOPE_IDENTITY();
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uTuan, @cid, N'Cảm ơn bạn, mình sẽ bổ sung thêm bài tập BCNF nữa.', DATEADD(DAY, -159, SYSDATETIME()), DATEADD(DAY, -159, SYSDATETIME())),
        (@pid, @uHa,   NULL, N'Thi thường hỏi tìm phụ thuộc hàm với khóa ứng viên trước rồi mới xác định dạng chuẩn.', DATEADD(DAY, -158, SYSDATETIME()), DATEADD(DAY, -158, SYSDATETIME()));
END

-- Bài TOEIC
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Lộ trình tự học TOEIC%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uHan, NULL, N'Mình cũng tự học theo bộ ETS, lên được 715 sau 3 tháng rưỡi.', DATEADD(DAY, -152, SYSDATETIME()), DATEADD(DAY, -152, SYSDATETIME())),
        (@pid, @uVy,  NULL, N'Part 7 đọc dài quá, có mẹo quản lý thời gian không bạn?', DATEADD(DAY, -151, SYSDATETIME()), DATEADD(DAY, -151, SYSDATETIME()));
END

-- Bài CTDL
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Kinh nghiệm học môn Cấu trúc dữ liệu%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uBao, NULL, N'Vẽ cây nhị phân ra giấy giúp hiểu đệ quy nhanh hơn hẳn.', DATEADD(DAY, -148, SYSDATETIME()), DATEADD(DAY, -148, SYSDATETIME())),
        (@pid, @uDuy, NULL, N'Nhớ ôn cả độ phức tạp O(n log n) với O(n^2) nữa nhé.', DATEADD(DAY, -147, SYSDATETIME()), DATEADD(DAY, -147, SYSDATETIME()));
END

-- Bài Eloquent vs Query Builder
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'So sánh Laravel Eloquent%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uLinh, NULL, N'Trong đồ án bọn mình kết hợp cả hai: CRUD dùng Eloquent, báo cáo phức tạp gọi SP qua DB::select.', DATEADD(DAY, -142, SYSDATETIME()), DATEADD(DAY, -142, SYSDATETIME()));
END

-- Bài Clustered Index
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Khi nào nên dùng Clustered Index%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uThang, NULL, N'Nhớ xem Execution Plan để biết câu truy vấn đang Index Seek hay Index Scan nha.', DATEADD(DAY, -130, SYSDATETIME()), DATEADD(DAY, -130, SYSDATETIME()));
    SET @cid = SCOPE_IDENTITY();
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uTruc, @cid, N'Đúng rồi, thêm INCLUDE column còn tránh được Key Lookup nữa.', DATEADD(DAY, -129, SYSDATETIME()), DATEADD(DAY, -129, SYSDATETIME()));
END

-- Bài WSL2 + Docker
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Cài đặt WSL2%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uKien, NULL, N'Lưu ý nhớ bật virtualization trong BIOS nếu Docker báo lỗi không khởi động được.', DATEADD(DAY, -124, SYSDATETIME()), DATEADD(DAY, -124, SYSDATETIME()));
END

-- Bài Checklist phỏng vấn Backend
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Checklist chuẩn bị trước khi phỏng vấn%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uAnh, NULL, N'Mình bị hỏi thêm về Transaction ACID và cách xử lý deadlock trong SQL Server.', DATEADD(DAY, -118, SYSDATETIME()), DATEADD(DAY, -118, SYSDATETIME())),
        (@pid, @uMinh, NULL, N'Chuẩn bị trước 2 câu chuyện khó khăn đã gặp trong đồ án là điểm cộng rất lớn.', DATEADD(DAY, -117, SYSDATETIME()), DATEADD(DAY, -117, SYSDATETIME()));
END

-- Bài Review sách
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Review 5 cuốn sách%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uThao, NULL, N'Atomic Habits dễ đọc mà áp dụng vào việc ôn thi hàng ngày hiệu quả lắm.', DATEADD(DAY, -110, SYSDATETIME()), DATEADD(DAY, -110, SYSDATETIME()));
END

-- Bài ERD
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Cách trình bày sơ đồ ERD%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uVy, NULL, N'Nhóm mình dùng dbdiagram.io với Mermaid để vẽ ERD, xuất ảnh nét căng.', DATEADD(DAY, -96, SYSDATETIME()), DATEADD(DAY, -96, SYSDATETIME()));
END

-- Bài Isolation level
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Giải thích dễ hiểu 4 mức cô lập%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uTuan, NULL, N'Khi demo phantom read trên lớp mở 2 tab SSMS chạy song song là thầy thích lắm.', DATEADD(DAY, -91, SYSDATETIME()), DATEADD(DAY, -91, SYSDATETIME()));
END

-- Bài Laravel + SQL Server
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Hướng dẫn kết nối Laravel 12%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uBao, NULL, N'Bài viết cứu cánh thật sự, nhớ để DB_PORT trống khi dùng named instance SQLEXPRESS!', DATEADD(DAY, -85, SYSDATETIME()), DATEADD(DAY, -85, SYSDATETIME()));
    SET @cid = SCOPE_IDENTITY();
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uHuy, @cid, N'Chuẩn rồi, để port 1433 mặc định đôi khi ODBC không tìm thấy SQLEXPRESS.', DATEADD(DAY, -84, SYSDATETIME()), DATEADD(DAY, -84, SYSDATETIME()));
END

-- Bài Laptop
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Nên mua laptop mới hay cũ%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uKhang, NULL, N'RAM 16GB giờ là mức tối thiểu nếu vừa mở Docker, SQL Server vừa mở trình duyệt.', DATEADD(DAY, -79, SYSDATETIME()), DATEADD(DAY, -79, SYSDATETIME()));
END

-- Bài CTE đệ quy
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Dùng CTE đệ quy%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uChau, NULL, N'Recursive CTE có giới hạn MAXRECURSION 100 mặc định, nhớ lưu ý tránh vòng lặp vô hạn.', DATEADD(DAY, -59, SYSDATETIME()), DATEADD(DAY, -59, SYSDATETIME()));
END

-- Bài N+1
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Tối ưu hiệu năng Blade view%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uYen, NULL, N'Bật Debugbar xem số câu SQL mỗi trang từ 30 câu tụt xuống còn 4 câu sướng lắm.', DATEADD(DAY, -55, SYSDATETIME()), DATEADD(DAY, -55, SYSDATETIME()));
END

-- Bài SP vs View
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'So sánh Stored Procedure và View%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uThang, NULL, N'Bổ sung thêm: Function không được thay đổi dữ liệu bảng còn SP thì được.', DATEADD(DAY, -46, SYSDATETIME()), DATEADD(DAY, -46, SYSDATETIME()));
END

-- Bài CSRF/XSS/SQLi
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Tìm hiểu CSRF, XSS%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uMinh, NULL, N'Không bao giờ nối chuỗi trực tiếp input của user vào câu SQL, luôn dùng tham số ? hoặc binding.', DATEADD(DAY, -31, SYSDATETIME()), DATEADD(DAY, -31, SYSDATETIME()));
END

-- Bài RBAC
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Phân quyền RBAC trong SQL Server%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uAdmin, NULL, N'Nhóm mình có thể demo trực tiếp bằng script 13 và 14 trên SSMS.', DATEADD(DAY, -23, SYSDATETIME()), DATEADD(DAY, -23, SYSDATETIME()));
END

-- Bài Backup & Restore
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Hướng dẫn backup và restore%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uGBao, NULL, N'Mẹo hay quá, mình vừa tạo 1 bản backup dự phòng cho cả nhóm.', DATEADD(DAY, -8, SYSDATETIME()), DATEADD(DAY, -8, SYSDATETIME()));
END

-- Bài SESSION_CONTEXT
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Dùng SESSION_CONTEXT%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uLinh, NULL, N'Cách này sạch hơn nhiều so với tạo bảng tạm lưu user hiện tại.', DATEADD(DAY, -5, SYSDATETIME()), DATEADD(DAY, -5, SYSDATETIME()));
    SET @cid = SCOPE_IDENTITY();
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uHuy, @cid, N'Đúng rồi, nhớ reset về NULL trong khối finally để không bị leak giữa các request.', DATEADD(DAY, -4, SYSDATETIME()), DATEADD(DAY, -4, SYSDATETIME()));
END

-- Bài Chart.js
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Thiết kế biểu đồ thống kê%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uTruc, NULL, N'Dữ liệu đủ 6 tháng nhìn biểu đồ đường với biểu đồ cột sinh động hẳn lên!', DATEADD(DAY, -3, SYSDATETIME()), DATEADD(DAY, -3, SYSDATETIME()));
END

-- Bài Checklist bảo vệ
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Checklist cuối cùng trước buổi bảo vệ%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uKhang, NULL, N'Cảm ơn nhóm, chúc cả lớp điểm cao môn HQTCSDL nhé!', DATEADD(DAY, -1, SYSDATETIME()), DATEADD(DAY, -1, SYSDATETIME())),
        (@pid, @uChau,  NULL, N'Chuẩn bị sẵn mấy câu hỏi phụ về Index với Deadlock nữa là tự tin.', DATEADD(HOUR, -18, SYSDATETIME()), DATEADD(HOUR, -18, SYSDATETIME()));
END

-- Bài Thông báo bảo vệ
SET @pid = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Thông báo lịch bảo vệ đồ án%');
IF @pid IS NOT NULL
BEGIN
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uHuy,  NULL, N'Nhóm em đã sẵn sàng demo web kết nối trực tiếp SQL Server ForumHQT ạ.', DATEADD(HOUR, -8, SYSDATETIME()), DATEADD(HOUR, -8, SYSDATETIME()));
    SET @cid = SCOPE_IDENTITY();
    INSERT INTO dbo.comments (post_id, user_id, parent_id, content, created_at, updated_at) VALUES
        (@pid, @uHa,   @cid, N'Em phụ trách demo phần Trigger và Transaction!', DATEADD(HOUR, -6, SYSDATETIME()), DATEADD(HOUR, -6, SYSDATETIME())),
        (@pid, @uTuan, @cid, N'Còn em demo phân quyền RBAC GRANT/DENY/REVOKE trên SSMS.', DATEADD(HOUR, -4, SYSDATETIME()), DATEADD(HOUR, -4, SYSDATETIME()));
END

-- 6. THÊM 10 BÁO CÁO VI PHẠM (pending / resolved / rejected)
DECLARE @pHidden INT = (SELECT TOP 1 id FROM dbo.posts WHERE status = N'hidden');
DECLARE @pLock2  INT = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Thắc mắc: Nên đi thực tập%');
DECLARE @pLock3  INT = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'AI coding assistant%');
DECLARE @pAct1   INT = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Rủ lập team đánh giải%');
DECLARE @pAct2   INT = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Tìm bạn ở ghép%');
DECLARE @pAct3   INT = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Review phim ngắn%');
DECLARE @pAct4   INT = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Nên mua laptop mới%');
DECLARE @pAct5   INT = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Tổng hợp 10 kênh YouTube%');
DECLARE @pAct6   INT = (SELECT TOP 1 id FROM dbo.posts WHERE title LIKE N'Mẹo giữ sức khỏe%');

INSERT INTO dbo.reports (post_id, comment_id, reporter_id, reason, status, resolved_by, resolved_at, created_at, updated_at) VALUES
    (@pHidden, NULL, @uThao,  N'Quảng cáo spam khóa học không đúng chủ đề diễn đàn.', N'resolved', @uAdmin, DATEADD(DAY, -10, SYSDATETIME()), DATEADD(DAY, -11, SYSDATETIME()), DATEADD(DAY, -10, SYSDATETIME())),
    (@pLock2,  NULL, @uMinh,  N'Thảo luận có nhiều ý kiến tranh cãi gay gắt, đề nghị khóa.', N'resolved', @uTuan, DATEADD(DAY, -68, SYSDATETIME()), DATEADD(DAY, -69, SYSDATETIME()), DATEADD(DAY, -68, SYSDATETIME())),
    (@pLock3,  NULL, @uYen,   N'Bình luận lạc đề nhiều, nên khóa tạm chủ đề.', N'resolved', @uAdmin, DATEADD(DAY, -37, SYSDATETIME()), DATEADD(DAY, -38, SYSDATETIME()), DATEADD(DAY, -37, SYSDATETIME())),
    (@pAct1,   NULL, @uKien,  N'Kiểm tra xem bài rủ chơi game có đúng chuyên mục Giải trí không.', N'rejected', @uHuy, DATEADD(DAY, -50, SYSDATETIME()), DATEADD(DAY, -51, SYSDATETIME()), DATEADD(DAY, -50, SYSDATETIME())),
    (@pAct2,   NULL, @uDuy,   N'Nghi vấn bài đăng tìm trọ đăng nhầm chuyên mục.', N'pending', NULL, NULL, DATEADD(DAY, -5, SYSDATETIME()), DATEADD(DAY, -5, SYSDATETIME())),
    (@pAct3,   NULL, @uHan,   N'Đề nghị kiểm tra liên kết playlist ngoài có an toàn không.', N'pending', NULL, NULL, DATEADD(DAY, -3, SYSDATETIME()), DATEADD(DAY, -3, SYSDATETIME())),
    (@pAct4,   NULL, @uGBao,  N'Báo cáo nhầm bài viết hữu ích.', N'rejected', @uAdmin, DATEADD(DAY, -78, SYSDATETIME()), DATEADD(DAY, -80, SYSDATETIME()), DATEADD(DAY, -78, SYSDATETIME())),
    (@pAct5,   NULL, @uVy,    N'Kiểm tra lại bản quyền danh sách kênh YouTube.', N'pending', NULL, NULL, DATEADD(DAY, -2, SYSDATETIME()), DATEADD(DAY, -2, SYSDATETIME())),
    (@pAct6,   NULL, @uChau,  N'Trùng nội dung với một bài chia sẻ sức khỏe cũ.', N'rejected', @uTuan, DATEADD(DAY, -135, SYSDATETIME()), DATEADD(DAY, -136, SYSDATETIME()), DATEADD(DAY, -135, SYSDATETIME())),
    (@pHidden, NULL, @uNam,   N'Tài khoản này đăng quảng cáo lặp lại nhiều lần.', N'pending', NULL, NULL, DATEADD(DAY, -1, SYSDATETIME()), DATEADD(DAY, -1, SYSDATETIME()));

-- 7. THÊM NHẬT KÝ AUDIT_LOGS
INSERT INTO dbo.audit_logs (user_id, action, target_table, target_id, old_value, new_value, description, created_at) VALUES
    (@uAdmin, N'BULK_SEED',         N'posts',      NULL,   NULL,      N'50 posts total', N'Nạp dữ liệu mẫu mở rộng phục vụ báo cáo HQTCSDL.', DATEADD(DAY, -1, SYSDATETIME())),
    (@uTuan,  N'LOCK_POST',         N'posts',      @pLock2, N'active', N'locked',         N'Khóa bài thảo luận thực tập năm 3 do tranh luận kéo dài.', DATEADD(DAY, -68, SYSDATETIME())),
    (@uAdmin, N'LOCK_POST',         N'posts',      @pLock3, N'active', N'locked',         N'Khóa bài AI coding assistant theo báo cáo thành viên.', DATEADD(DAY, -37, SYSDATETIME())),
    (@uAdmin, N'HIDE_POST',         N'posts',      @pHidden,N'active', N'hidden',         N'Ẩn bài quảng cáo spam khóa học.', DATEADD(DAY, -10, SYSDATETIME())),
    (@uAdmin, N'RESOLVE_REPORT',    N'reports',    1,      N'pending', N'resolved',       N'Xử lý báo cáo bài viết vi phạm nội quy.', DATEADD(DAY, -10, SYSDATETIME())),
    (@uHuy,   N'REJECT_REPORT',     N'reports',    4,      N'pending', N'rejected',       N'Từ chối báo cáo vì bài đăng đúng chuyên mục Giải trí.', DATEADD(DAY, -50, SYSDATETIME())),
    (@uAdmin, N'CREATE_CATEGORY',   N'categories', @c6,    NULL,       N'Cơ sở dữ liệu',  N'Tạo chuyên mục Cơ sở dữ liệu.', DATEADD(DAY, -165, SYSDATETIME())),
    (@uAdmin, N'CREATE_CATEGORY',   N'categories', @c7,    NULL,       N'Lập trình Web',  N'Tạo chuyên mục Lập trình Web.', DATEADD(DAY, -165, SYSDATETIME())),
    (@uAdmin, N'CREATE_CATEGORY',   N'categories', @c8,    NULL,       N'Ngoại ngữ',      N'Tạo chuyên mục Ngoại ngữ.', DATEADD(DAY, -165, SYSDATETIME())),
    (@uTuan,  N'REJECT_REPORT',     N'reports',    9,      N'pending', N'rejected',       N'Bài viết có nội dung mới, không trùng lặp.', DATEADD(DAY, -135, SYSDATETIME()));

-- 8. ĐỒNG BỘ LẠI CỘT ĐẾM post_count VÀ comment_count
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

PRINT N'=== TỔNG KẾT DỮ LIỆU FORUMHQT ===';
SELECT N'users' AS bang, COUNT(*) AS so_dong FROM dbo.users
UNION ALL SELECT N'categories', COUNT(*) FROM dbo.categories
UNION ALL SELECT N'posts', COUNT(*) FROM dbo.posts
UNION ALL SELECT N'comments', COUNT(*) FROM dbo.comments
UNION ALL SELECT N'reports', COUNT(*) FROM dbo.reports
UNION ALL SELECT N'audit_logs', COUNT(*) FROM dbo.audit_logs;
GO
