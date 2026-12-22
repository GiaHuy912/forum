# SQL Server – Diễn đàn Sinh viên (`ForumHQT`)

Tài liệu SQL Server cho **ERD 9 bảng** dùng chung, phần quản lý bài viết của **Nguyễn Thạc Gia Huy (Nhóm trưởng)**, quản lý chuyên mục của **Vũ Huy Hoàng** và bình luận lồng nhau của **Trịnh Quang Huy**.

---

## 1. Thứ tự chạy script (SSMS hoặc `sqlcmd`)

> **Nếu đã chạy 01 → 03 → 02 → 04**, chạy thêm **05 → 06** cho chuyên mục và **07 → 08** cho bình luận. Hai phần này độc lập. Nếu đã có nền chung và chỉ cần phần Trịnh Quang Huy, chạy **07 → 08**. Không chạy lại 01 trên DB đang dùng vì script sẽ xóa và tạo lại 9 bảng.

Khi tạo mới môi trường demo, chạy theo thứ tự sau để trigger đồng bộ ngay từ lúc nạp dữ liệu mẫu.

1. `01_schema_9_tables.sql` — Tạo DB `ForumHQT` + 9 bảng + khóa ngoại + ràng buộc + index.
2. `03_huy_ntg_objects.sql` — Tạo 5 đối tượng SQL Server của Nguyễn Thạc Gia Huy.
3. `02_seed_data.sql` — Nạp dữ liệu mẫu tiếng Việt (3 role, 10 permission, 8 user, 5 chuyên mục, 15 bài viết, bình luận lồng nhau, báo cáo, audit log).
4. `04_huy_ntg_test_demo.sql` — Chạy kiểm thử toàn bộ 5 đối tượng + kiểm chứng `ROLLBACK SẠCH`.
5. [05_hoang_vh_objects.sql](05_hoang_vh_objects.sql) — Tạo hoặc cập nhật 5 đối tượng chính và thủ tục gộp chuyên mục.
6. [06_hoang_vh_test_demo.sql](06_hoang_vh_test_demo.sql) — Kiểm thử phần chuyên mục trong một phiên mới trên dữ liệu mẫu.
7. [07_huy_tq_objects.sql](07_huy_tq_objects.sql) — Tạo hoặc cập nhật 5 đối tượng chính và trigger phụ cho bình luận.
8. [08_huy_tq_test_demo.sql](08_huy_tq_test_demo.sql) — Demo bình luận, xóa nhánh, hoàn tác và chống spam trong một cửa sổ SSMS.

Ví dụ bằng `sqlcmd` (PowerShell):

```powershell
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\01_schema_9_tables.sql
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\03_huy_ntg_objects.sql
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\02_seed_data.sql
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\04_huy_ntg_test_demo.sql
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\05_hoang_vh_objects.sql
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\06_hoang_vh_test_demo.sql
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\07_huy_tq_objects.sql
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\08_huy_tq_test_demo.sql
```

*(Lưu ý: luôn dùng `-f 65001` khi chạy bằng `sqlcmd` để giữ đúng tiếng Việt UTF-8.)*

---

## 2. ERD 9 bảng (`ForumHQT`)

```mermaid
erDiagram
    roles ||--o{ role_permissions : has
    permissions ||--o{ role_permissions : assigned_to
    roles ||--o{ users : grants
    users ||--o{ posts : writes
    categories ||--o{ posts : contains
    posts ||--o{ comments : has
    users ||--o{ comments : writes
    comments ||--o{ comments : replies_to
    posts ||--o{ reports : reported_in
    comments ||--o{ reports : reported_in
    users ||--o{ reports : submits
    users ||--o{ reports : resolves
    users ||--o{ audit_logs : performs

    roles {
        int id PK
        nvarchar name UK
        nvarchar description
    }
    permissions {
        int id PK
        nvarchar code UK
        nvarchar name
    }
    role_permissions {
        int role_id PK, FK
        int permission_id PK, FK
    }
    users {
        int id PK
        int role_id FK
        nvarchar name
        nvarchar email UK
        nvarchar password
        int reputation
        bit is_active
    }
    categories {
        int id PK
        nvarchar name UK
        nvarchar description
        int post_count
    }
    posts {
        int id PK
        int user_id FK
        int category_id FK
        nvarchar title
        nvarchar content
        nvarchar status
        int comment_count
    }
    comments {
        int id PK
        int post_id FK
        int user_id FK
        int parent_id FK
        nvarchar content
    }
    reports {
        int id PK
        int post_id FK
        int comment_id FK
        int reporter_id FK
        nvarchar reason
        nvarchar status
        int resolved_by FK
    }
    audit_logs {
        int id PK
        int user_id FK
        nvarchar action
        nvarchar target_table
        int target_id
        nvarchar old_value
        nvarchar new_value
        nvarchar description
    }
```

---

## 3. 5 đối tượng SQL Server của Nguyễn Thạc Gia Huy

| Loại | Tên đối tượng | Vai trò |
| --- | --- | --- |
| **View** | `dbo.vw_post_overview` | Tổng hợp bài viết + tác giả + vai trò + chuyên mục + `post_count` + số bình luận. |
| **Function** | `dbo.fn_count_posts_in_category` | Đếm số bài thực tế trong 1 chuyên mục để đối chiếu với `categories.post_count`. |
| **Stored Procedure** | `dbo.sp_search_posts` | Tìm kiếm theo từ khóa (tiêu đề/nội dung/tác giả), lọc chuyên mục & trạng thái, phân trang `OFFSET/FETCH`. |
| **Trigger** | `dbo.trg_posts_sync_category_count` | `AFTER INSERT, UPDATE, DELETE` trên `posts` — đồng bộ set-based `categories.post_count`. |
| **Transaction** | `dbo.sp_tx_transfer_post_category` | Khóa `UPDLOCK, HOLDLOCK`, kiểm tra hợp lệ, chuyển chuyên mục + kích hoạt trigger + ghi `audit_logs`, lỗi là `ROLLBACK` sạch. |

---

## 4. Kịch bản demo trực tiếp (2–3 phút)

1. **Mở đầu (30 giây):** Mở trang `/admin` (`Tổng quan quản trị`) giới thiệu bài toán Diễn đàn Sinh viên và **ERD 9 bảng** (có thể mở sơ đồ trong tài liệu này hoặc Database Diagram trên SSMS).
2. **Demo tìm kiếm & lọc bài (45 giây):** Sang `/admin/posts` → gõ từ khóa `SQL`, lọc trạng thái `active` → giải thích dữ liệu lấy qua `sp_search_posts` (`OFFSET/FETCH` + tái sử dụng `vw_post_overview`).
3. **Demo Chuyển chuyên mục + Trigger + Transaction (60–90 giây):**
   - Bấm **Chuyển CM** trên 1 bài thuộc *Học tập* → chọn *Công nghệ* → nhập ghi chú → bấm thực hiện.
   - Mở `/admin/categories` chỉ vào `post_count` của *Học tập* giảm 1, *Công nghệ* tăng 1 và cột đối chiếu `fn_count_posts_in_category` vẫn **KHỚP**.
   - Quay lại `/admin/posts` → bấm **Chuyển CM** → bật **Nhập ID chuyên mục thủ công** → nhập `999999` → báo lỗi `Chuyên mục đích không tồn tại. Giao tác đã được ROLLBACK.` → mở `/admin` kiểm tra `audit_logs` không sinh bản ghi rác.
   - *(Tùy chọn mở SSMS)*: chạy `04_huy_ntg_test_demo.sql` để show trực tiếp output SQL Server (`KHỚP`, `ROLLBACK SẠCH`).

---

## 5. Kết nối Laravel trực tiếp với SQL Server (khi cài xong `pdo_sqlsrv`)

Trong `.env`:

```env
DB_CONNECTION=sqlsrv
DB_HOST=127.0.0.1
DB_PORT=1433
DB_DATABASE=ForumHQT
DB_USERNAME=your_sql_login
DB_PASSWORD=your_password
SESSION_DRIVER=file
CACHE_STORE=file
QUEUE_CONNECTION=sync
```

Khi `DB_CONNECTION=sqlsrv`, `App\Services\PostDatabaseService` sẽ **tự động** gọi trực tiếp:
- `dbo.vw_post_overview`
- `dbo.fn_count_posts_in_category`
- `dbo.sp_search_posts`
- `dbo.sp_tx_transfer_post_category`
(và để `dbo.trg_posts_sync_category_count` tự động đồng bộ `post_count`).

Nếu chọn `DB_CONNECTION=sqlite`, Laravel dùng dữ liệu riêng trong SQLite. Với `sqlsrv`, PHP cần driver phù hợp. Nếu kết nối thất bại, ứng dụng báo lỗi và không tự chuyển cơ sở dữ liệu.

---

## 6. Vũ Huy Hoàng – Quản lý chuyên mục

Chạy phần này trong SSMS hoặc bằng `sqlcmd` trên SQL Server. Lệnh `php artisan migrate` khi dùng SQLite chỉ cập nhật cơ sở dữ liệu của Laravel.

| Đối tượng | Chức năng |
| --- | --- |
| `dbo.vw_category_statistics` | Hiển thị cả chuyên mục rỗng, đếm bài, bình luận gồm cả trả lời, bài bị khóa và xác định bài mới nhất. |
| `dbo.fn_get_category_comment_rate` | Tính số bình luận trung bình trên mỗi bài, làm tròn 2 chữ số. Trả về 0 nếu chưa có bài hoặc ID không tồn tại. |
| `dbo.sp_create_category` | Bỏ khoảng trắng ở hai đầu tên, báo lỗi 51203 khi trùng tên và trả ID mới qua `@category_id OUTPUT`. |
| `dbo.trg_categories_prevent_delete` | Kiểm tra trực tiếp bảng `posts`. Chỉ một chuyên mục còn bài cũng đủ chặn cả lệnh xóa nhiều dòng. |
| `dbo.sp_tx_delete_category_safe` | Xóa chuyên mục rỗng và ghi `DELETE_CATEGORY` trong cùng giao dịch. |
| `dbo.sp_tx_merge_categories` (phụ) | Chuyển toàn bộ bài sang đích, xóa nguồn và ghi `MERGE_CATEGORIES`. Trigger ở file 03 đồng bộ `post_count`. |

### Mở trang quản trị trên Windows với SQL Server Express

Khi đã chạy 01, 03, 02 và 05, có thể dùng trang chuyên mục ngay. Chạy thêm [07_huy_tq_objects.sql](07_huy_tq_objects.sql) trong SSMS nếu muốn mở bài viết và đọc bình luận. Giữ nguyên dữ liệu hiện có, không chạy lại 01. Các bảng trong `ForumHQT` do script SQL quản lý. Không chạy migration hay seeder của SQLite trên đó.

Cần PHP, thư mục `vendor`, file `.env` có `APP_KEY` và `APP_ENV=local`, quyền Windows truy cập `ForumHQT` và [Microsoft ODBC Driver 17 hoặc 18](https://learn.microsoft.com/sql/connect/odbc/download-odbc-driver-for-sql-server). Mở PowerShell tại thư mục gốc dự án.

```powershell
.\database\sql\Start-Forum.ps1 -Instance SQLEXPRESS01 -GetDriver
```

- Đổi `SQLEXPRESS01` theo tên instance trong SSMS. Script ưu tiên PHP ở `%LOCALAPPDATA%\php85`, sau đó tìm trong PATH. Các biến kết nối chỉ áp dụng cho phiên chạy. Script giữ nguyên file `.env` và dùng xác thực Windows.
- Nếu PHP đã nạp `pdo_sqlsrv`, có thể bỏ `-GetDriver`. Tùy chọn này cho phép tải gói [Microsoft 5.14.0](https://github.com/microsoft/msphpsql/releases/tag/v5.14.0) khi thiếu driver trên PHP 8.4–8.6, kiểm tra SHA-256 và nạp DLL tạm thời. Không sửa `php.ini`.
- Lần đầu, `php artisan forum:admin-demo` yêu cầu tự đặt mật khẩu cho `admin@test.com` nếu tài khoản còn giữ nguyên giá trị mẫu của file 02. Mật khẩu có ít nhất 10 ký tự. Những lần sau, lệnh giữ nguyên mật khẩu. Khi cấu hình `.env` thủ công, chạy lệnh này trước `php artisan serve`.
- Mở [Đăng nhập](http://127.0.0.1:8000/login), sau đó vào [Quản lý chuyên mục](http://127.0.0.1:8000/admin/categories). Kiểm tra nhãn **SQL Server**. Bấm Ctrl+C trong PowerShell để dừng.

### Demo trực tiếp trên web

1. Xem số bài, bình luận, trung bình bình luận/bài, bài khóa và bài mới nhất. Mở **Đối chiếu số bài viết** để so sánh số đã lưu với số thực tế.
2. Tạo lại **Học tập** để kiểm tra lỗi 51203. Bấm biểu tượng thùng rác của chuyên mục còn bài rồi xác nhận để kiểm tra lỗi 51204. Hai thao tác thất bại đều giữ nguyên dữ liệu.
3. Tạo một chuyên mục thử, xóa khi còn trống rồi kiểm tra nhật ký. Khi thử gộp, dùng hai chuyên mục thử riêng. Bài viết và bình luận được giữ lại, chuyên mục nguồn bị xóa. **Thao tác thành công trên web được lưu thật.**

Nếu chỉ chạy SQLite, chọn `DB_CONNECTION=sqlite`, chạy `php artisan migrate --database=sqlite` và chỉ chạy `php artisan db:seed --database=sqlite` khi cần tạo dữ liệu mẫu trên cơ sở dữ liệu trống. Mở web bằng `php artisan serve`. Tài khoản SQLite mẫu dùng `admin@test.com` và `password123`.

### Demo trên SSMS trong 2–3 phút

Mở file 06 trong cửa sổ truy vấn mới và nhấn **F5** để chạy toàn bộ. Đọc lần lượt các bảng kết quả.

1. Trên dữ liệu mẫu, **Học tập** có 4 bài và 5 bình luận, trung bình **1,25** bình luận/bài. View nhóm bình luận theo bài trước khi nối bảng để mỗi bài chỉ được đếm một lần.
2. Tạo lại **Học tập** gặp lỗi **51203**. Xóa chuyên mục này gặp lỗi **51204**. Kết quả `ROLLBACK SẠCH` xác nhận 4 bài vẫn còn và số nhật ký của chuyên mục không đổi.
3. Xóa chuyên mục rỗng thành công. Gộp 2 bài vào đích có sẵn 1 bài để thấy 3 bài, 1 bình luận và 1 bài khóa. Kiểm tra hai dòng nhật ký trước khi hoàn tác.

Cuối file 06, `open_transactions` phải bằng **0**. Các dòng thử và nhật ký tương ứng được hoàn tác. Giá trị tự tăng `IDENTITY` vẫn có thể nhảy số. Khi gọi riêng các thủ tục ngoài giao dịch thử, dữ liệu và nhật ký được lưu khi thành công.

---

## 7. Trần Đức Thiện – Kiểm duyệt báo cáo, Thống kê Chart.js & Khóa bài viết

Chạy thêm `09_thien_td_objects.sql` và kiểm thử bằng `10_thien_td_test_demo.sql`:

| Đối tượng | Chức năng |
| --- | --- |
| `dbo.fn_calc_user_reputation` | Tính điểm uy tín: `(bài × 5) + (bình luận × 2) − (vi phạm đã duyệt × 10)`, tối thiểu 0. |
| `dbo.vw_user_activity_ranking` | Xếp hạng thành viên theo bài viết, bình luận, vi phạm và điểm uy tín. |
| `dbo.sp_get_forum_dashboard_report` | Trả về 2 tập dữ liệu (theo chuyên mục & theo tháng) phục vụ biểu đồ Chart.js. |
| `dbo.trg_posts_audit_update_log` | Trigger `AFTER UPDATE` trên `posts`: tự ghi giá trị cũ → mới vào `audit_logs`. |
| `dbo.sp_tx_resolve_report` | Transaction duyệt/từ chối báo cáo: khóa bài, trừ uy tín tác giả, ghi `audit_logs` nguyên tử (lỗi → `ROLLBACK`). |
| `dbo.sp_tx_lock_old_posts` (phụ) | Transaction khóa hàng loạt bài viết cũ hơn N ngày. |

---

## 8. Trịnh Quang Huy – Bình luận lồng nhau, đồng bộ đếm và chống spam

Trên `ForumHQT` đã có dữ liệu mẫu, chỉ cần **một cửa sổ SSMS**. Chạy [07_huy_tq_objects.sql](07_huy_tq_objects.sql) để cài các đối tượng, sau đó mở [08_huy_tq_test_demo.sql](08_huy_tq_test_demo.sql) và nhấn **F5**. Nếu đã cài 07 thì chỉ cần chạy 08. Không chạy lại 01 vì sẽ mất dữ liệu.

| Đối tượng | Chức năng |
| --- | --- |
| `vw_comment_details` | Hiển thị bình luận, tác giả, bài viết và bình luận cha. |
| `fn_count_post_comments` | Đếm tất cả bình luận của một bài, kể cả trả lời lồng nhau. |
| `sp_add_comment` | Kiểm tra tài khoản, bài mở, nội dung và bình luận cha; trả ID mới. |
| `trg_comments_validate_and_sync` | Chặn bài khóa, trả lời sai bài, vòng lặp và spam; đồng bộ `comment_count`. |
| `sp_tx_delete_comment_tree` | Dùng CTE đệ quy để xóa cả nhánh, giữ báo cáo và ghi nhật ký trong cùng giao dịch. |
| `trg_comments_audit_update` (phụ) | Ghi nội dung cũ và mới khi sửa bình luận. |

### Demo SQL Server trong 2–3 phút

1. **Đăng và trả lời:** tạo gốc → con → cháu. `after_add` tăng 3 và bằng `actual_count`.
2. **Xóa cả nhánh:** lưu điểm `before_delete`, xóa 3 bình luận. `after_delete` trở về số ban đầu. Báo cáo của cháu được chuyển về bài viết.
3. **Hoàn tác:** sau khi thủ tục xóa xong, script giả lập lỗi trước khi giao dịch ngoài được chốt. `CATCH` quay lại điểm lưu: 3 bình luận, bộ đếm và liên kết báo cáo được khôi phục; nhật ký xóa cũng được hoàn tác. Trên dữ liệu mẫu, bộ đếm lần lượt là **3 → 6 → 3 → 6**. Lệnh `ROLLBACK` cuối dọn dữ liệu thử, đưa bộ đếm về **3**.
4. **Kiểm tra trigger:** các lỗi dự kiến là **51302** (bài khóa), **51307** (gửi trùng trong 30 giây) và **51309** (lượt thứ 6 trong 60 giây). Kết thúc phải thấy `ĐẠT – ROLLBACK SẠCH` và `open_transactions = 0`. Giá trị `IDENTITY` có thể nhảy số.

### Demo web Laravel với SQLite

Từ thư mục gốc chạy `php artisan migrate`. Chỉ chạy `php artisan db:seed --class=ForumSeeder` nếu chưa có tài khoản mẫu. Sau đó chạy `php artisan db:seed --class=CommentDemoSeeder` để lấy đường dẫn bài mở và bài khóa, rồi `php artisan serve`.

- Trên bài mở, thử trả lời nhiều cấp và xóa một nhánh. Đăng nhập bằng quản trị viên mẫu để đối chiếu số đếm. Bài khóa không hiện ô nhập.
- Mỗi tài khoản được gửi tối đa 5 bình luận trong 60 giây gần nhất, tính cả trả lời trên mọi bài. Sửa hoặc gửi thất bại không tính lượt; xóa không trả lại lượt. Cùng tác giả, bài, bình luận cha và nội dung thì phải chờ 30 giây. Web báo số giây còn chờ.
- Thao tác trên web được lưu. SQLite và SQL Server là hai cơ sở dữ liệu riêng. Kiểm thử web bằng `php artisan test --compact --filter=CommentControllerTest`.
