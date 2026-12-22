/* =====================================================================
   HỆ QUẢN TRỊ CSDL - DỰ ÁN: DIỄN ĐÀN SINH VIÊN (FORUM HQT)
   File: 01_schema_9_tables.sql
   Mô tả: Tạo cơ sở dữ liệu ForumHQT với ERD 9 bảng chuẩn SQL Server.
   Danh sách 9 bảng:
     1. roles
     2. permissions
     3. role_permissions
     4. users
     5. categories
     6. posts
     7. comments
     8. reports
     9. audit_logs
   Lưu ý SQL Server:
     - Bảng comments tránh lỗi "multiple cascade paths" bằng ON DELETE NO ACTION
       trên các khóa ngoại (xóa cây bình luận xử lý qua SP + Transaction + CTE).
     - Đồng bộ categories.post_count xử lý qua Trigger trg_posts_sync_category_count.
   ===================================================================== */

IF DB_ID(N'ForumHQT') IS NULL
BEGIN
    CREATE DATABASE ForumHQT;
END
GO

USE ForumHQT;
GO

SET NOCOUNT ON;
GO

-- Xóa bảng theo thứ tự phụ thuộc khóa ngoại (nếu chạy lại từ đầu)
IF OBJECT_ID(N'dbo.audit_logs', N'U') IS NOT NULL DROP TABLE dbo.audit_logs;
IF OBJECT_ID(N'dbo.reports', N'U') IS NOT NULL DROP TABLE dbo.reports;
IF OBJECT_ID(N'dbo.comments', N'U') IS NOT NULL DROP TABLE dbo.comments;
IF OBJECT_ID(N'dbo.posts', N'U') IS NOT NULL DROP TABLE dbo.posts;
IF OBJECT_ID(N'dbo.categories', N'U') IS NOT NULL DROP TABLE dbo.categories;
IF OBJECT_ID(N'dbo.role_permissions', N'U') IS NOT NULL DROP TABLE dbo.role_permissions;
IF OBJECT_ID(N'dbo.users', N'U') IS NOT NULL DROP TABLE dbo.users;
IF OBJECT_ID(N'dbo.permissions', N'U') IS NOT NULL DROP TABLE dbo.permissions;
IF OBJECT_ID(N'dbo.roles', N'U') IS NOT NULL DROP TABLE dbo.roles;
GO

-- 1. Bảng vai trò (RBAC)
CREATE TABLE dbo.roles (
    id          INT IDENTITY(1,1) NOT NULL,
    name        NVARCHAR(50)      NOT NULL,
    description NVARCHAR(255)     NULL,
    created_at  DATETIME2(0)      NOT NULL CONSTRAINT DF_roles_created_at DEFAULT SYSDATETIME(),
    updated_at  DATETIME2(0)      NOT NULL CONSTRAINT DF_roles_updated_at DEFAULT SYSDATETIME(),
    CONSTRAINT PK_roles PRIMARY KEY CLUSTERED (id),
    CONSTRAINT UQ_roles_name UNIQUE (name)
);
GO

-- 2. Bảng quyền hạn (RBAC)
CREATE TABLE dbo.permissions (
    id          INT IDENTITY(1,1) NOT NULL,
    code        NVARCHAR(100)     NOT NULL,
    name        NVARCHAR(150)     NOT NULL,
    description NVARCHAR(255)     NULL,
    created_at  DATETIME2(0)      NOT NULL CONSTRAINT DF_permissions_created_at DEFAULT SYSDATETIME(),
    CONSTRAINT PK_permissions PRIMARY KEY CLUSTERED (id),
    CONSTRAINT UQ_permissions_code UNIQUE (code)
);
GO

-- 3. Bảng trung gian phân quyền (vai trò - quyền hạn)
CREATE TABLE dbo.role_permissions (
    role_id       INT NOT NULL,
    permission_id INT NOT NULL,
    CONSTRAINT PK_role_permissions PRIMARY KEY CLUSTERED (role_id, permission_id),
    CONSTRAINT FK_role_permissions_role FOREIGN KEY (role_id) REFERENCES dbo.roles(id) ON DELETE CASCADE,
    CONSTRAINT FK_role_permissions_permission FOREIGN KEY (permission_id) REFERENCES dbo.permissions(id) ON DELETE CASCADE
);
GO

-- 4. Bảng người dùng
CREATE TABLE dbo.users (
    id                INT IDENTITY(1,1) NOT NULL,
    role_id           INT               NOT NULL,
    name              NVARCHAR(150)     NOT NULL,
    email             NVARCHAR(190)     NOT NULL,
    password          NVARCHAR(255)     NOT NULL,
    reputation        INT               NOT NULL CONSTRAINT DF_users_reputation DEFAULT 0,
    is_active         BIT               NOT NULL CONSTRAINT DF_users_is_active DEFAULT 1,
    email_verified_at DATETIME2(0)      NULL,
    remember_token    NVARCHAR(100)     NULL,
    created_at        DATETIME2(0)      NOT NULL CONSTRAINT DF_users_created_at DEFAULT SYSDATETIME(),
    updated_at        DATETIME2(0)      NOT NULL CONSTRAINT DF_users_updated_at DEFAULT SYSDATETIME(),
    CONSTRAINT PK_users PRIMARY KEY CLUSTERED (id),
    CONSTRAINT UQ_users_email UNIQUE (email),
    CONSTRAINT FK_users_role FOREIGN KEY (role_id) REFERENCES dbo.roles(id) ON DELETE NO ACTION
);
GO

-- 5. Bảng chuyên mục
CREATE TABLE dbo.categories (
    id          INT IDENTITY(1,1) NOT NULL,
    name        NVARCHAR(150)     NOT NULL,
    description NVARCHAR(500)     NULL,
    post_count  INT               NOT NULL CONSTRAINT DF_categories_post_count DEFAULT 0,
    created_at  DATETIME2(0)      NOT NULL CONSTRAINT DF_categories_created_at DEFAULT SYSDATETIME(),
    updated_at  DATETIME2(0)      NOT NULL CONSTRAINT DF_categories_updated_at DEFAULT SYSDATETIME(),
    CONSTRAINT PK_categories PRIMARY KEY CLUSTERED (id),
    CONSTRAINT UQ_categories_name UNIQUE (name),
    CONSTRAINT CK_categories_post_count CHECK (post_count >= 0)
);
GO

-- 6. Bảng bài viết
CREATE TABLE dbo.posts (
    id            INT IDENTITY(1,1) NOT NULL,
    user_id       INT               NOT NULL,
    category_id   INT               NULL,
    title         NVARCHAR(255)     NOT NULL,
    content       NVARCHAR(MAX)     NOT NULL,
    status        NVARCHAR(20)      NOT NULL CONSTRAINT DF_posts_status DEFAULT N'active',
    comment_count INT               NOT NULL CONSTRAINT DF_posts_comment_count DEFAULT 0,
    created_at    DATETIME2(0)      NOT NULL CONSTRAINT DF_posts_created_at DEFAULT SYSDATETIME(),
    updated_at    DATETIME2(0)      NOT NULL CONSTRAINT DF_posts_updated_at DEFAULT SYSDATETIME(),
    CONSTRAINT PK_posts PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_posts_user FOREIGN KEY (user_id) REFERENCES dbo.users(id) ON DELETE NO ACTION,
    CONSTRAINT FK_posts_category FOREIGN KEY (category_id) REFERENCES dbo.categories(id) ON DELETE NO ACTION,
    CONSTRAINT CK_posts_status CHECK (status IN (N'active', N'locked', N'hidden')),
    CONSTRAINT CK_posts_comment_count CHECK (comment_count >= 0)
);
GO

-- 7. Bảng bình luận (hỗ trợ reply lồng nhau qua parent_id)
CREATE TABLE dbo.comments (
    id         INT IDENTITY(1,1) NOT NULL,
    post_id    INT               NOT NULL,
    user_id    INT               NOT NULL,
    parent_id  INT               NULL,
    content    NVARCHAR(2000)    NOT NULL,
    created_at DATETIME2(0)      NOT NULL CONSTRAINT DF_comments_created_at DEFAULT SYSDATETIME(),
    updated_at DATETIME2(0)      NOT NULL CONSTRAINT DF_comments_updated_at DEFAULT SYSDATETIME(),
    CONSTRAINT PK_comments PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_comments_post FOREIGN KEY (post_id) REFERENCES dbo.posts(id) ON DELETE NO ACTION,
    CONSTRAINT FK_comments_user FOREIGN KEY (user_id) REFERENCES dbo.users(id) ON DELETE NO ACTION,
    CONSTRAINT FK_comments_parent FOREIGN KEY (parent_id) REFERENCES dbo.comments(id) ON DELETE NO ACTION
);
GO

-- 8. Bảng báo cáo vi phạm
CREATE TABLE dbo.reports (
    id          INT IDENTITY(1,1) NOT NULL,
    post_id     INT               NULL,
    comment_id  INT               NULL,
    reporter_id INT               NOT NULL,
    reason      NVARCHAR(500)     NOT NULL,
    status      NVARCHAR(20)      NOT NULL CONSTRAINT DF_reports_status DEFAULT N'pending',
    resolved_by INT               NULL,
    resolved_at DATETIME2(0)      NULL,
    created_at  DATETIME2(0)      NOT NULL CONSTRAINT DF_reports_created_at DEFAULT SYSDATETIME(),
    updated_at  DATETIME2(0)      NOT NULL CONSTRAINT DF_reports_updated_at DEFAULT SYSDATETIME(),
    CONSTRAINT PK_reports PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_reports_post FOREIGN KEY (post_id) REFERENCES dbo.posts(id) ON DELETE NO ACTION,
    CONSTRAINT FK_reports_comment FOREIGN KEY (comment_id) REFERENCES dbo.comments(id) ON DELETE NO ACTION,
    CONSTRAINT FK_reports_reporter FOREIGN KEY (reporter_id) REFERENCES dbo.users(id) ON DELETE NO ACTION,
    CONSTRAINT FK_reports_resolver FOREIGN KEY (resolved_by) REFERENCES dbo.users(id) ON DELETE NO ACTION,
    CONSTRAINT CK_reports_status CHECK (status IN (N'pending', N'resolved', N'rejected')),
    CONSTRAINT CK_reports_target CHECK (post_id IS NOT NULL OR comment_id IS NOT NULL)
);
GO

-- 9. Bảng nhật ký hệ thống (Audit Logs)
CREATE TABLE dbo.audit_logs (
    id           INT IDENTITY(1,1) NOT NULL,
    user_id      INT               NULL,
    action       NVARCHAR(100)     NOT NULL,
    target_table NVARCHAR(100)     NOT NULL,
    target_id    INT               NULL,
    old_value    NVARCHAR(MAX)     NULL,
    new_value    NVARCHAR(MAX)     NULL,
    description  NVARCHAR(500)     NULL,
    created_at   DATETIME2(0)      NOT NULL CONSTRAINT DF_audit_logs_created_at DEFAULT SYSDATETIME(),
    CONSTRAINT PK_audit_logs PRIMARY KEY CLUSTERED (id),
    CONSTRAINT FK_audit_logs_user FOREIGN KEY (user_id) REFERENCES dbo.users(id) ON DELETE SET NULL
);
GO

-- Chỉ mục hỗ trợ tìm kiếm, lọc và phân trang hiệu quả
CREATE NONCLUSTERED INDEX IX_posts_category_created ON dbo.posts(category_id, created_at DESC) INCLUDE (title, user_id, status, comment_count);
CREATE NONCLUSTERED INDEX IX_posts_user_created ON dbo.posts(user_id, created_at DESC);
CREATE NONCLUSTERED INDEX IX_posts_status ON dbo.posts(status);
CREATE NONCLUSTERED INDEX IX_comments_post_id ON dbo.comments(post_id, parent_id);
CREATE NONCLUSTERED INDEX IX_audit_logs_created ON dbo.audit_logs(created_at DESC);
GO

PRINT N'Đã tạo thành công cơ sở dữ liệu ForumHQT với 9 bảng.';
GO
