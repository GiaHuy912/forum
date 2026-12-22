USE ForumHQT;
GO

-- 1. TAO DATABASE ROLE
IF DATABASE_PRINCIPAL_ID('forum_admin') IS NULL
    CREATE ROLE forum_admin;
GO

IF DATABASE_PRINCIPAL_ID('forum_moderator') IS NULL
    CREATE ROLE forum_moderator;
GO

IF DATABASE_PRINCIPAL_ID('forum_member') IS NULL
    CREATE ROLE forum_member;
GO

-- 2. PHAN QUYEN ADMIN
GRANT CONTROL ON DATABASE::ForumHQT TO forum_admin;
GO

-- 3. PHAN QUYEN MODERATOR
GRANT SELECT ON dbo.posts TO forum_moderator;
GRANT SELECT ON dbo.categories TO forum_moderator;
GRANT SELECT ON dbo.reports TO forum_moderator;
GRANT EXECUTE ON dbo.sp_update_user_role TO forum_moderator;

DENY INSERT, UPDATE, DELETE, ALTER
ON OBJECT::dbo.roles TO forum_moderator;
GO

-- 4. PHAN QUYEN MEMBER
GRANT SELECT ON dbo.posts TO forum_member;
GRANT SELECT ON dbo.categories TO forum_member;
GRANT INSERT ON dbo.posts TO forum_member;
GRANT UPDATE ON dbo.posts TO forum_member;
GRANT INSERT ON dbo.comments TO forum_member;

DENY SELECT ON OBJECT::dbo.users TO forum_member;
DENY SELECT ON OBJECT::dbo.audit_logs TO forum_member;
DENY EXECUTE ON SCHEMA::dbo TO forum_member;
GO

-- 5. TAO USER DEMO KHONG CAN LOGIN
IF DATABASE_PRINCIPAL_ID('demo_admin') IS NULL
    CREATE USER demo_admin WITHOUT LOGIN;

IF DATABASE_PRINCIPAL_ID('demo_moderator') IS NULL
    CREATE USER demo_moderator WITHOUT LOGIN;

IF DATABASE_PRINCIPAL_ID('demo_member') IS NULL
    CREATE USER demo_member WITHOUT LOGIN;
GO

-- 6. GAN USER VAO ROLE
ALTER ROLE forum_admin ADD MEMBER demo_admin;
ALTER ROLE forum_moderator ADD MEMBER demo_moderator;
ALTER ROLE forum_member ADD MEMBER demo_member;
GO

-- 7. TEST MEMBER: DENY USERS
EXECUTE AS USER = 'demo_member';

SELECT USER_NAME() AS db_user_name;

BEGIN TRY
    SELECT * FROM dbo.users;
END TRY
BEGIN CATCH
    SELECT ERROR_MESSAGE() AS member_users_denied;
END CATCH;

-- TEST MEMBER: DENY AUDIT_LOGS
BEGIN TRY
    SELECT * FROM dbo.audit_logs;
END TRY
BEGIN CATCH
    SELECT ERROR_MESSAGE() AS member_audit_denied;
END CATCH;

REVERT;
GO

-- 8. TEST MODERATOR: DENY SUA ROLES
EXECUTE AS USER = 'demo_moderator';

BEGIN TRY
    UPDATE dbo.roles
    SET description = N'Test permission'
    WHERE id = 1;
END TRY
BEGIN CATCH
    SELECT ERROR_MESSAGE() AS moderator_roles_denied;
END CATCH;

REVERT;
GO

-- 9. KIEM TRA ROLE
SELECT
    dp.name AS database_role,
    mp.name AS database_user
FROM sys.database_role_members drm
JOIN sys.database_principals dp
    ON drm.role_principal_id = dp.principal_id
JOIN sys.database_principals mp
    ON drm.member_principal_id = mp.principal_id
WHERE dp.name IN (
    'forum_admin',
    'forum_moderator',
    'forum_member'
);
GO
