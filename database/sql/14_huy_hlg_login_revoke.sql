/* ==========================================
   HOANG LA GIA HUY - LOGIN, USER, ROLE, REVOKE
   ========================================== */

-- 1. Tao SQL Server Login
USE master;
GO

IF SUSER_ID(N'login_forum_admin') IS NULL
    CREATE LOGIN login_forum_admin
    WITH PASSWORD = 'HqtForum@2026#Admin';
GO

IF SUSER_ID(N'login_forum_moderator') IS NULL
    CREATE LOGIN login_forum_moderator
    WITH PASSWORD = 'HqtForum@2026#Mod';
GO

IF SUSER_ID(N'login_forum_member') IS NULL
    CREATE LOGIN login_forum_member
    WITH PASSWORD = 'HqtForum@2026#Member';
GO

-- 2. Tao Database User tu Login
USE ForumHQT;
GO

-- Xoa cac User demo cu (WITHOUT LOGIN)
IF DATABASE_PRINCIPAL_ID(N'demo_admin') IS NOT NULL
    DROP USER demo_admin;
GO

IF DATABASE_PRINCIPAL_ID(N'demo_moderator') IS NOT NULL
    DROP USER demo_moderator;
GO

IF DATABASE_PRINCIPAL_ID(N'demo_member') IS NOT NULL
    DROP USER demo_member;
GO

-- Tao User gan voi Login
CREATE USER demo_admin FOR LOGIN login_forum_admin;
CREATE USER demo_moderator FOR LOGIN login_forum_moderator;
CREATE USER demo_member FOR LOGIN login_forum_member;
GO

-- 3. Gan User vao Database Role
ALTER ROLE forum_admin ADD MEMBER demo_admin;
ALTER ROLE forum_moderator ADD MEMBER demo_moderator;
ALTER ROLE forum_member ADD MEMBER demo_member;
GO

-- 4. GRANT va REVOKE
-- Cap quyen UPDATE tam thoi cho forum_member
GRANT UPDATE ON OBJECT::dbo.categories TO forum_member;
GO

-- Thu hoi quyen UPDATE vua cap
REVOKE UPDATE ON OBJECT::dbo.categories FROM forum_member;
GO

-- 5. Kiem tra ket qua REVOKE
EXECUTE AS USER = 'demo_member';

SELECT
    USER_NAME() AS DatabaseUser,
    HAS_PERMS_BY_NAME(
        'dbo.categories',
        'OBJECT',
        'UPDATE'
    ) AS HasUpdatePermission;

REVERT;
GO

-- 6. Kiem tra User va Role
SELECT
    dp.name AS DatabaseUser,
    rp.name AS DatabaseRole
FROM sys.database_role_members drm
JOIN sys.database_principals rp
    ON drm.role_principal_id = rp.principal_id
JOIN sys.database_principals dp
    ON drm.member_principal_id = dp.principal_id
WHERE dp.name IN (
    'demo_admin',
    'demo_moderator',
    'demo_member'
)
ORDER BY rp.name;
GO

-- 7. Kiem tra cac Login
SELECT name, type_desc
FROM sys.server_principals
WHERE name IN (
    'login_forum_admin',
    'login_forum_moderator',
    'login_forum_member'
);
GO