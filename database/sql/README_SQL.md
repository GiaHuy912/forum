# SQL Server – Diễn đàn Sinh viên (`ForumHQT`)

Tài liệu & script SQL Server cho phần của **Nguyễn Thạc Gia Huy (Nhóm trưởng)** và khung **ERD 9 bảng** dùng chung cho cả nhóm 5 thành viên.

---

## 1. Thứ tự chạy script (SSMS hoặc `sqlcmd`)

Chạy theo đúng thứ tự sau để Trigger đồng bộ ngay từ lúc nạp dữ liệu mẫu:

1. `01_schema_9_tables.sql` — Tạo DB `ForumHQT` + 9 bảng + khóa ngoại + ràng buộc + index.
2. `03_huy_ntg_objects.sql` — Tạo 5 đối tượng SQL Server của Nguyễn Thạc Gia Huy.
3. `02_seed_data.sql` — Nạp dữ liệu mẫu tiếng Việt (3 role, 10 permission, 8 user, 5 chuyên mục, 15 bài viết, bình luận lồng nhau, báo cáo, audit log).
4. `04_huy_ntg_test_demo.sql` — Chạy kiểm thử toàn bộ 5 đối tượng + kiểm chứng `ROLLBACK SẠCH`.

Ví dụ bằng `sqlcmd` (PowerShell):

```powershell
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\01_schema_9_tables.sql
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\03_huy_ntg_objects.sql
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\02_seed_data.sql
sqlcmd -S .\SQLEXPRESS -E -C -b -f 65001 -i database\sql\04_huy_ntg_test_demo.sql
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
