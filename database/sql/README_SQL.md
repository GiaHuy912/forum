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
8. [08_huy_tq_test_demo.sql](08_huy_tq_test_demo.sql) — Demo đăng, trả lời, chống spam, xóa nhánh và gây lỗi khi ghi nhật ký để kiểm tra hoàn tác.

**Thử riêng hai phiên SSMS:** mở [08a – phiên A](08a_huy_tq_session_A.sql) và [08b – phiên B](08b_huy_tq_session_B.sql) trong hai kết nối, nhấn F5 theo thứ tự **A → B → A → B**. Không chạy nối tiếp hai file này trong một phiên `sqlcmd`.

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
DB_USERNAME=sa
DB_PASSWORD=your_password
```

Khi `DB_CONNECTION=sqlsrv`, `App\Services\PostDatabaseService` sẽ **tự động** gọi trực tiếp:
- `dbo.vw_post_overview`
- `dbo.fn_count_posts_in_category`
- `dbo.sp_search_posts`
- `dbo.sp_tx_transfer_post_category`
(và để `dbo.trg_posts_sync_category_count` tự động đồng bộ `post_count`).

Trên máy chưa cài `pdo_sqlsrv` cho PHP 8.5, `PostDatabaseService` tự chạy chế độ SQLite tương thích để web vẫn demo được đầy đủ giao diện & luồng nghiệp vụ.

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

### Demo trên SSMS trong 2–3 phút

Mở file 06 trong cửa sổ truy vấn mới và nhấn **F5** để chạy toàn bộ. Đọc lần lượt các bảng kết quả.

1. Trên dữ liệu mẫu, **Học tập** có 4 bài và 5 bình luận, trung bình **1,25** bình luận/bài. View nhóm bình luận theo bài trước khi nối bảng để mỗi bài chỉ được đếm một lần.
2. Tạo lại **Học tập** gặp lỗi **51203**. Xóa chuyên mục này gặp lỗi **51204**. Kết quả `ROLLBACK SẠCH` xác nhận 4 bài vẫn còn và số nhật ký của chuyên mục không đổi.
3. Xóa chuyên mục rỗng thành công. Gộp 2 bài vào đích có sẵn 1 bài để thấy 3 bài, 1 bình luận và 1 bài khóa. Kiểm tra hai dòng nhật ký trước khi hoàn tác.

Cuối file 06, `open_transactions` phải bằng **0**. Các dòng thử và nhật ký tương ứng được hoàn tác. Giá trị tự tăng `IDENTITY` vẫn có thể nhảy số. Khi gọi riêng các thủ tục ngoài giao dịch thử, dữ liệu và nhật ký được lưu khi thành công.

---

<<<<<<< HEAD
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
=======
## 7. Trịnh Quang Huy – Bình luận lồng nhau, đồng bộ đếm và chống spam

Với `ForumHQT` đã có dữ liệu mẫu, chạy [07](07_huy_tq_objects.sql) rồi mở [08](08_huy_tq_test_demo.sql) trong cửa sổ SSMS mới, nhấn **F5**. Không chạy lại 01. File 07 cập nhật đối tượng và bổ sung hai chỉ mục, không tạo thêm bảng nghiệp vụ. Với instance mặc định `MSSQLSERVER`, chạy từ thư mục gốc:

```powershell
sqlcmd -S . -E -C -b -f 65001 -d ForumHQT -i database\sql\07_huy_tq_objects.sql
sqlcmd -S . -E -C -b -f 65001 -d ForumHQT -i database\sql\08_huy_tq_test_demo.sql
```

Dùng SQL Server 2017 trở lên. Chạy thử trên cơ sở dữ liệu demo, không có giao dịch mở. File 08 cần quyền tạo trigger trên `audit_logs` để gây lỗi có kiểm soát. Không có công tắc gây lỗi trong thủ tục thật.

| Loại | Đối tượng | Chức năng |
| --- | --- | --- |
| View | `dbo.vw_comment_details` | Hiện tác giả, bài viết, nội dung và tác giả bình luận cha. Bình luận gốc có `parent_id` bằng `NULL`. |
| Function | `dbo.fn_count_post_comments` | Đếm theo `post_id` ở mọi cấp, kể cả trả lời của trả lời. Trả 0 khi không có bình luận. |
| Stored Procedure | `dbo.sp_add_comment` | Khóa tài khoản rồi bài và bình luận cha trong giao dịch. Kiểm tra trạng thái, cha cùng bài và nội dung 2–2000 ký tự. Trả ID qua `@comment_id OUTPUT`. |
| Trigger | `dbo.trg_comments_validate_and_sync` | Chặn bài khóa/ẩn, trả lời chéo bài, vòng lặp, gửi trùng và vượt giới hạn. Ghi `CREATE_COMMENT` và đồng bộ `posts.comment_count`, kể cả lệnh nhiều dòng. |
| Trigger phụ | `dbo.trg_comments_audit_update` | Ghi `UPDATE_COMMENT` với nội dung cũ và mới khi thực sự thay đổi. Người sửa lấy từ `SESSION_CONTEXT(N'actor_user_id')`, để `NULL` nếu chưa khai báo. |
| Transaction | `dbo.sp_tx_delete_comment_tree` | CTE đệ quy lấy nhánh, giữ báo cáo, xóa trong một lệnh, ghi `DELETE_COMMENT_TREE` và trả `@deleted_count OUTPUT`. Nếu lỗi, hoàn tác giao dịch. |

### Quy tắc chống spam

- **5 lượt trong 60 giây trượt cho mỗi tài khoản** trên toàn diễn đàn, gồm cả bình luận gốc và trả lời. Không đặt lại theo phút đồng hồ. Gửi lần 6 bị chặn với mã **51309**. Xóa không hoàn lại lượt. Sửa hoặc gửi thất bại không tính thêm lượt.
- **30 giây cho nội dung trùng** với bình luận đang có của cùng tác giả, trên cùng bài và cùng `parent_id` (kể cả hai giá trị `NULL`). Sau khi bỏ khoảng trắng hai đầu, so sánh có phân biệt hoa thường. Mã lỗi **51307**.
- Đúng mốc 30 hoặc 60 giây, lượt cũ hết hạn. Nếu vướng cả hai, thông báo theo thời gian chờ lâu hơn. Ví dụ: lượt lâu nhất trong 5 lượt vừa gửi cách đây 40 giây thì chờ thêm **20 giây**, không phải 60. Trên SQL Server, `ERROR_STATE()` mang số giây cho lần gửi đơn lẻ. Một lệnh có hơn 5 dòng của cùng tác giả phải tách nhỏ.
- Nhật ký `CREATE_COMMENT` giữ tác giả, ID và giờ gửi, không lưu bản sao nội dung. Chỉ mục theo người và thời gian hỗ trợ kiểm tra nhanh. `DELETE_COMMENT_TREE` giữ số dòng xóa và trên SQL Server còn lưu các liên kết báo cáo cũ.

### Demo trên web Laravel

Trong thư mục gốc, với `DB_CONNECTION=sqlite`, chạy:

```powershell
php artisan migrate
php artisan db:seed --class=ForumSeeder
php artisan db:seed --class=CommentDemoSeeder
php artisan serve
```

`ForumSeeder` tạo tài khoản mẫu trên cơ sở dữ liệu mới. Nếu đã có tài khoản mẫu, bỏ qua dòng này. `CommentDemoSeeder` in ra đường dẫn của **bài mở** và **bài khóa**; chạy lại không nhân đôi dữ liệu. Đăng nhập bằng tài khoản quản trị mẫu để xem `comment_count` bên cạnh số thực tế.

1. Mở **Thảo luận: cách ôn thi SQL Server**. Ban đầu có 4 bình luận: một nhánh 3 cấp và một bình luận riêng. Đăng bình luận mới, bấm **Trả lời** rồi trả lời tiếp. Gửi trùng vào cùng bình luận cha để xem số giây phải chờ. Thử nội dung khác sau khi đã gửi đủ 5 lượt trong 60 giây; bản nháp vẫn nằm ở đúng ô trả lời. Dữ liệu mẫu vừa thêm cũng có thể nằm trong cửa sổ 60 giây.
2. Mở **Đã chốt danh sách nhóm thực hành CSDL**. Trang báo đã khóa, không hiển thị ô nhập. Chạy mục 2 của bản demo SQL bằng cách thực thi toàn bộ file 08 để chứng minh trigger chặn lệnh ghi trực tiếp.
3. Trên bài mở, chọn **Xóa cả nhánh** ở bình luận gốc vừa tạo. Xác nhận số bình luận giảm đúng số dòng vừa xóa và nhánh khác vẫn còn. Các thao tác trên web được lưu, khác với file 08 tự hoàn tác.

SQLite dùng `CommentDatabaseService` để kiểm tra giới hạn, trigger để ghi lượt gửi và đồng bộ đếm, khóa ngoại `ON DELETE CASCADE` để xóa nhánh. Chạy `php artisan test --compact --filter=CommentControllerTest` để thử các mốc thời gian và lỗi ghi nhật ký trên SQLite trong bộ nhớ. SQLite không có bảng `reports` của `ForumHQT`.

Khi kết nối `sqlsrv` đã được cấu hình, `CommentDatabaseService` đọc view và hàm đếm, gọi hai thủ tục trong file 07 và để trigger SQL Server kiểm tra dữ liệu, đồng bộ đếm, ghi nhật ký. Hai cơ sở dữ liệu **không tự đồng bộ**. `php artisan migrate` trên SQLite không cài T-SQL. Không chạy các migration SQLite lên `ForumHQT`.

### Demo 2–3 phút trên dữ liệu mẫu SQL Server

1. **Đăng và trả lời:** Xem ba dòng gốc → con → cháu trong view. `after_add` phải tăng 3 so với `before_add` và bằng `actual_count`. Script còn kiểm tra nhật ký sửa hai dòng và chuyển cả nhánh sang bài khác để đối chiếu hai bộ đếm trước khi hoàn tác.
2. **Thử bài khóa:** Ghi trực tiếp hai dòng trên một bài mở và một bài khóa, không gọi thủ tục. Trigger báo **51302**, cả hai dòng đều không được lưu.
3. **Xóa nhánh:** Xóa một gốc có hai con và một cháu. `deleted_count = 4`, số đếm trở về ban đầu và `unaffected_comment_id` vẫn còn. Khóa ngoại `NO ACTION` không cần đổi sang `CASCADE`. Báo cáo của cháu được giữ lại, gắn với bài viết và lưu liên kết cũ trong `old_value.report_links` của nhật ký. Script quay về điểm lưu trước khi xóa để kiểm tra cả nhánh, bộ đếm và liên kết báo cáo được khôi phục.
4. **Lỗi giữa giao dịch:** sau khi khôi phục nhánh ở bước 3, xóa lại. Trigger thử chỉ phát lỗi **51820** ở lần ghi nhật ký khi 4 dòng đã biến mất, bộ đếm đã giảm và báo cáo đã chuyển về bài. `CATCH` trong thủ tục khôi phục điểm lưu khi giao dịch còn cho phép. Trước khi dọn dữ liệu thử, đối chiếu `before_delete = restored_count = actual_count`, `restored_report_target` là ID cháu và `delete_logs = 0`. Cuối cùng hoàn tác giao dịch ngoài để bỏ cả trigger thử. Khi `XACT_STATE() = -1` phải hoàn tác toàn bộ, không thể quay về điểm lưu hay `COMMIT`.
5. **Chống spam:** đọc `wait_seconds` ở **51307** và **51309**. File 08 dời thời điểm của riêng dòng thử để minh họa thời gian còn lại, kiểm tra lệnh nhiều dòng và đúng hai mốc hết hạn, không cần chờ một phút.

Các lỗi dự kiến khác: **51304** (cha khác bài), **51306** (vòng lặp), **51308** (ID xóa không tồn tại). Kết thúc phải thấy `ĐẠT – ROLLBACK SẠCH`, `open_transactions = 0` và `transaction_state = 0`. Các dòng thử được hoàn tác; giá trị `IDENTITY` vẫn có thể nhảy số.

### Hai phiên SSMS: xóa nhánh trong lúc có người trả lời

Mở [08a_huy_tq_session_A.sql](08a_huy_tq_session_A.sql) và [08b_huy_tq_session_B.sql](08b_huy_tq_session_B.sql) trong **hai cửa sổ truy vấn mới**, cùng instance. Dùng chế độ giao dịch mặc định, chỉ chạy một cặp demo tại một thời điểm. Không cần sửa ID hoặc bôi đen từng đoạn. Giữ nguyên hai kết nối trong cả bốn lượt.

| Nhấn F5 | Điều cần quan sát |
| --- | --- |
| **A lần 1** | Xóa nhánh có con nhưng chưa chốt giao dịch. `open_transactions = 1` ở **bước này** là chủ ý. |
| **B lần 1** | Trả lời đúng `root_id` mà A đang xóa. B chờ khóa khoảng 2 giây rồi nhận **1222**. `session_a` khác `session_b`. B tự hoàn tác và khôi phục `LOCK_TIMEOUT`. |
| **A lần 2** | Hoàn tác thao tác xóa và nhả khóa. Kiểm tra gốc, con, số đếm và nhật ký. |
| **B lần 2** | Trả lời thành công. `with_reply = before_count + 1`. Sau khi tự hoàn tác: `after_rollback = before_count`, `orphans = 0`, `open_transactions = 0`. |

Đây là kịch bản **A hoàn tác**, không phải A xóa vĩnh viễn. Trên dữ liệu gốc, A thấy số lượng từ 3 xuống 1, còn B sau khi nhả khóa thấy 3 → 4 → 3. ID giữa hai phiên được truyền qua bảng tạm `##huy_tq_reply_target`, không thêm bảng vào ERD.

> Nếu dừng giữa chừng, trong **cửa sổ A dành riêng cho demo** chạy `IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;` rồi đóng cả hai kết nối để bỏ bảng tạm. **Không `COMMIT`**, vì A đang thử xóa trên nhánh có sẵn của dữ liệu mẫu.
>>>>>>> origin/main
