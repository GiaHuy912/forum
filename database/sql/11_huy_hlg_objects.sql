
USE ForumHQT;
GO

/* =====================================================
   1. VIEW: Bao cao nhat ky he thong
   ===================================================== */
CREATE OR ALTER VIEW dbo.vw_audit_log_report
AS
SELECT
    al.id AS audit_id,
    al.user_id,
    u.name AS user_name,
    u.email,
    r.name AS role_name,
    al.action,
    al.target_table,
    al.target_id,
    al.old_value,
    al.new_value,
    al.description,
    al.created_at
FROM dbo.audit_logs AS al
LEFT JOIN dbo.users AS u
    ON al.user_id = u.id
LEFT JOIN dbo.roles AS r
    ON u.role_id = r.id;
GO

/* =====================================================
   2. FUNCTION: Kiem tra quyen nguoi dung
   ===================================================== */
CREATE OR ALTER FUNCTION dbo.fn_check_user_permission
(
    @user_id INT,
    @permission_code NVARCHAR(100)
)
RETURNS BIT
AS
BEGIN
    DECLARE @result BIT = 0;

    IF EXISTS
    (
        SELECT 1
        FROM dbo.users AS u
        INNER JOIN dbo.role_permissions AS rp
            ON u.role_id = rp.role_id
        INNER JOIN dbo.permissions AS p
            ON rp.permission_id = p.id
        WHERE u.id = @user_id
          AND u.is_active = 1
          AND p.code = @permission_code
    )
    BEGIN
        SET @result = 1;
    END;

    RETURN @result;
END;
GO

/* =====================================================
   3. TRIGGER: Bao ve Admin cuoi cung
   ===================================================== */
CREATE OR ALTER TRIGGER dbo.trg_users_protect_last_admin
ON dbo.users
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @total_admin INT;
    DECLARE @deleted_admin INT;

    SELECT @total_admin = COUNT(*)
    FROM dbo.users AS u
    INNER JOIN dbo.roles AS r
        ON u.role_id = r.id
    WHERE r.name = N'admin'
      AND u.is_active = 1;

    SELECT @deleted_admin = COUNT(*)
    FROM deleted AS d
    INNER JOIN dbo.roles AS r
        ON d.role_id = r.id
    WHERE r.name = N'admin'
      AND d.is_active = 1;

    IF @total_admin - @deleted_admin < 1
    BEGIN
        THROW 51401,
            N'Khong the xoa Admin cuoi cung trong he thong.',
            1;
    END;

    DELETE u
    FROM dbo.users AS u
    INNER JOIN deleted AS d
        ON u.id = d.id;
END;
GO

/* =====================================================
   4. STORED PROCEDURE: Thay doi vai tro
   ===================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_update_user_role
    @user_id INT,
    @new_role_id INT,
    @actor_user_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @old_role_id INT;
    DECLARE @old_role_name NVARCHAR(50);
    DECLARE @new_role_name NVARCHAR(50);
    DECLARE @total_admin INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Kiem tra quyen cua nguoi thuc hien
        IF dbo.fn_check_user_permission(
            @actor_user_id, N'user.manage'
        ) = 0
        BEGIN
            THROW 51402, N'Ban khong co quyen thay doi vai tro.', 1;
        END;

        -- Kiem tra vai tro moi
        SELECT @new_role_name = name
        FROM dbo.roles
        WHERE id = @new_role_id;

        IF @new_role_name IS NULL
        BEGIN
            THROW 51403, N'Vai tro moi khong ton tai.', 1;
        END;

        -- Khoa tai khoan can thay doi
        SELECT
            @old_role_id = u.role_id,
            @old_role_name = r.name
        FROM dbo.users AS u WITH (UPDLOCK, HOLDLOCK)
        INNER JOIN dbo.roles AS r
            ON u.role_id = r.id
        WHERE u.id = @user_id;

        IF @old_role_id IS NULL
        BEGIN
            THROW 51404, N'Tai khoan khong ton tai.', 1;
        END;

        -- Khong cho phep ha quyen Admin cuoi cung
        IF @old_role_name = N'admin'
           AND @new_role_name <> N'admin'
        BEGIN
            SELECT @total_admin = COUNT(*)
            FROM dbo.users AS u WITH (UPDLOCK, HOLDLOCK)
            INNER JOIN dbo.roles AS r
                ON u.role_id = r.id
            WHERE r.name = N'admin'
              AND u.is_active = 1;

            IF @total_admin <= 1
            BEGIN
                THROW 51405,
                    N'Khong the thay doi vai tro cua Admin cuoi cung.',
                    1;
            END;
        END;

        UPDATE dbo.users
        SET role_id = @new_role_id,
            updated_at = SYSDATETIME()
        WHERE id = @user_id;

        INSERT INTO dbo.audit_logs
        (
            user_id,
            action,
            target_table,
            target_id,
            old_value,
            new_value,
            description
        )
        VALUES
        (
            @actor_user_id,
            N'UPDATE_USER_ROLE',
            N'users',
            @user_id,
            CONCAT(N'role=', @old_role_name),
            CONCAT(N'role=', @new_role_name),
            N'Thay doi vai tro tai khoan.'
        );

        COMMIT TRANSACTION;

        SELECT N'Thay doi vai tro thanh cong.' AS message;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;

        THROW;
    END CATCH;
END;
GO

/* =====================================================
   5. TRANSACTION: Tao tai khoan va gan vai tro
   ===================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_tx_create_user_with_role
    @name NVARCHAR(150),
    @email NVARCHAR(190),
    @password_hash NVARCHAR(255),
    @role_id INT,
    @actor_user_id INT,
    @new_user_id INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SET @new_user_id = NULL;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF dbo.fn_check_user_permission(
            @actor_user_id, N'user.manage'
        ) = 0
        BEGIN
            THROW 51406, N'Ban khong co quyen tao tai khoan.', 1;
        END;

        IF NOT EXISTS
        (
            SELECT 1
            FROM dbo.roles
            WHERE id = @role_id
        )
        BEGIN
            THROW 51407, N'Vai tro khong ton tai.', 1;
        END;

        IF NULLIF(LTRIM(RTRIM(@name)), N'') IS NULL
           OR NULLIF(LTRIM(RTRIM(@email)), N'') IS NULL
           OR NULLIF(@password_hash, N'') IS NULL
        BEGIN
            THROW 51408, N'Thong tin tai khoan khong hop le.', 1;
        END;

        IF EXISTS
        (
            SELECT 1
            FROM dbo.users WITH (UPDLOCK, HOLDLOCK)
            WHERE email = @email
        )
        BEGIN
            THROW 51409, N'Email da ton tai.', 1;
        END;

        INSERT INTO dbo.users
        (
            role_id,
            name,
            email,
            password,
            reputation,
            is_active
        )
        VALUES
        (
            @role_id,
            LTRIM(RTRIM(@name)),
            LTRIM(RTRIM(@email)),
            @password_hash,
            0,
            1
        );

        SET @new_user_id = SCOPE_IDENTITY();

        INSERT INTO dbo.audit_logs
        (
            user_id,
            action,
            target_table,
            target_id,
            old_value,
            new_value,
            description
        )
        VALUES
        (
            @actor_user_id,
            N'CREATE_USER',
            N'users',
            @new_user_id,
            NULL,
            CONCAT(N'role_id=', @role_id),
            N'Tao tai khoan moi va gan vai tro.'
        );

        COMMIT TRANSACTION;

        SELECT
            @new_user_id AS new_user_id,
            N'Tao tai khoan thanh cong.' AS message;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;

        SET @new_user_id = NULL;
        THROW;
    END CATCH;
END;
GO

/* =====================================================
   STORED PROCEDURE PHU: Doi mat khau
   ===================================================== */
CREATE OR ALTER PROCEDURE dbo.sp_change_user_password
    @user_id INT,
    @password_hash NVARCHAR(255),
    @actor_user_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRANSACTION;

        IF @actor_user_id <> @user_id
           AND dbo.fn_check_user_permission(
               @actor_user_id, N'user.manage'
           ) = 0
        BEGIN
            THROW 51410, N'Ban khong co quyen doi mat khau tai khoan nay.', 1;
        END;

        IF NOT EXISTS
        (
            SELECT 1
            FROM dbo.users
            WHERE id = @user_id
        )
        BEGIN
            THROW 51411, N'Tai khoan khong ton tai.', 1;
        END;

        IF NULLIF(@password_hash, N'') IS NULL
        BEGIN
            THROW 51412, N'Mat khau khong hop le.', 1;
        END;

        UPDATE dbo.users
        SET password = @password_hash,
            updated_at = SYSDATETIME()
        WHERE id = @user_id;

        INSERT INTO dbo.audit_logs
        (
            user_id,
            action,
            target_table,
            target_id,
            description
        )
        VALUES
        (
            @actor_user_id,
            N'CHANGE_PASSWORD',
            N'users',
            @user_id,
            N'Thay doi mat khau tai khoan.'
        );

        COMMIT TRANSACTION;

        SELECT N'Doi mat khau thanh cong.' AS message;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;

        THROW;
    END CATCH;
END;
GO

