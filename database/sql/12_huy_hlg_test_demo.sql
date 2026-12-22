
USE ForumHQT;
GO

SET NOCOUNT ON;

PRINT N'========== 1. KIEM TRA DU LIEU VA PHAN QUY ==========';

-- Lay ID cac vai tro
DECLARE @admin_role INT;
DECLARE @moderator_role INT;
DECLARE @member_role INT;

SELECT @admin_role = id
FROM dbo.roles
WHERE name = N'admin';

SELECT @moderator_role = id
FROM dbo.roles
WHERE name = N'moderator';

SELECT @member_role = id
FROM dbo.roles
WHERE name = N'member';

IF @admin_role IS NULL
   OR @moderator_role IS NULL
   OR @member_role IS NULL
BEGIN
    THROW 51501, N'Thieu vai tro admin, moderator hoac member.', 1;
END;

-- Tim tai khoan Admin co quyen tao tai khoan
DECLARE @admin_user_id INT;

SELECT TOP 1 @admin_user_id = u.id
FROM dbo.users AS u
WHERE u.role_id = @admin_role
  AND u.is_active = 1
  AND dbo.fn_check_user_permission(
      u.id, N'user.manage'
  ) = 1
ORDER BY u.id;

IF @admin_user_id IS NULL
BEGIN
    THROW 51502,
        N'Khong tim thay Admin co quyen user.manage. Kiem tra seed data.',
        1;
END;

-- Hien thi tai khoan va vai tro
SELECT
    u.id,
    u.name,
    u.email,
    r.name AS role_name,
    u.is_active
FROM dbo.users AS u
INNER JOIN dbo.roles AS r
    ON u.role_id = r.id
ORDER BY u.id;

-- Kiem tra quyen Admin
SELECT
    @admin_user_id AS admin_user_id,
    dbo.fn_check_user_permission(
        @admin_user_id, N'user.manage'
    ) AS can_create_user,
    dbo.fn_check_user_permission(
        @admin_user_id, N'user.manage'
    ) AS can_update_role;

-- Kiem tra quyen cua Member
SELECT TOP 1
    u.id AS member_user_id,
    dbo.fn_check_user_permission(
        u.id, N'audit.view'
    ) AS can_view_audit
FROM dbo.users AS u
WHERE u.role_id = @member_role
  AND u.is_active = 1
ORDER BY u.id;


PRINT N'========== 2. KIEM TRA TAO TAI KHOAN ==========';

DECLARE @new_user_id INT;
DECLARE @demo_email NVARCHAR(190);

SET @demo_email =
    CONCAT(
        N'demo_hlg_',
        REPLACE(CONVERT(NVARCHAR(36), NEWID()), N'-', N''),
        N'@example.test'
    );

-- Giao dich ngoai de hoan tac toan bo du lieu demo
BEGIN TRANSACTION;

BEGIN TRY

    EXEC dbo.sp_tx_create_user_with_role
        @name = N'Tai khoan Demo HLG',
        @email = @demo_email,
        @password_hash = N'DEMO_HASH_NOT_FOR_LOGIN',
        @role_id = @member_role,
        @actor_user_id = @admin_user_id,
        @new_user_id = @new_user_id OUTPUT;

    SELECT
        u.id,
        u.name,
        u.email,
        r.name AS role_name
    FROM dbo.users AS u
    INNER JOIN dbo.roles AS r
        ON u.role_id = r.id
    WHERE u.id = @new_user_id;

    PRINT N'TAO TAI KHOAN THANH CONG';

    -- Doi vai tro Member thanh Moderator
    EXEC dbo.sp_update_user_role
        @user_id = @new_user_id,
        @new_role_id = @moderator_role,
        @actor_user_id = @admin_user_id;

    -- Kiem tra nhat ky trong giao dich thu
    SELECT *
    FROM dbo.vw_audit_log_report
    WHERE target_id = @new_user_id
      AND target_table = N'users'
    ORDER BY created_at DESC;

    -- Hoan tac ca tao tai khoan, doi vai tro va nhat ky
    ROLLBACK TRANSACTION;

    PRINT N'ROLLBACK SACH - DU LIEU DEMO DA DUOC HOAN TAC';

END TRY
BEGIN CATCH

    IF XACT_STATE() <> 0
        ROLLBACK TRANSACTION;

    SELECT
        ERROR_NUMBER() AS error_number,
        ERROR_MESSAGE() AS error_message;

    PRINT N'LOI KHI KIEM TRA TAO TAI KHOAN';

END CATCH;


PRINT N'========== 3. KIEM TRA BAO VE ADMIN CUOI CUNG ==========';

DECLARE @last_admin_id INT;
DECLARE @admin_before INT;
DECLARE @admin_after INT;

SELECT @admin_before = COUNT(*)
FROM dbo.users AS u
INNER JOIN dbo.roles AS r
    ON u.role_id = r.id
WHERE r.name = N'admin'
  AND u.is_active = 1;

IF @admin_before = 1
BEGIN
    SELECT TOP 1 @last_admin_id = u.id
    FROM dbo.users AS u
    INNER JOIN dbo.roles AS r
        ON u.role_id = r.id
    WHERE r.name = N'admin'
      AND u.is_active = 1;

    BEGIN TRY

        DELETE FROM dbo.users
        WHERE id = @last_admin_id;

        PRINT N'LOI: HE THONG DA CHO XOA ADMIN CUOI CUNG';

    END TRY
    BEGIN CATCH

        SELECT
            ERROR_NUMBER() AS error_number,
            ERROR_MESSAGE() AS error_message;

        PRINT N'DA CHAN XOA ADMIN CUOI CUNG';

    END CATCH;
END
ELSE
BEGIN
    PRINT N'CO NHIEU ADMIN - BO QUA TEST XOA ADMIN CUOI CUNG';
END;

SELECT @admin_after = COUNT(*)
FROM dbo.users AS u
INNER JOIN dbo.roles AS r
    ON u.role_id = r.id
WHERE r.name = N'admin'
  AND u.is_active = 1;

SELECT
    @admin_before AS admin_before,
    @admin_after AS admin_after,
    CASE
        WHEN @admin_after >= 1 THEN N'DAT - ADMIN VAN TON TAI'
        ELSE N'KHONG DAT'
    END AS test_result;


PRINT N'========== 4. KIEM TRA VIEW NHAT KY ==========';

SELECT TOP 20
    audit_id,
    user_name,
    role_name,
    action,
    target_table,
    target_id,
    description,
    created_at
FROM dbo.vw_audit_log_report
ORDER BY created_at DESC;


PRINT N'========== 5. KIEM TRA TRANG THAI GIAO DICH ==========';

SELECT
    @@TRANCOUNT AS open_transactions,
    XACT_STATE() AS transaction_state;

IF @@TRANCOUNT = 0 AND XACT_STATE() = 0
    PRINT N'DAT - ROLLBACK SACH';
ELSE
    PRINT N'CAN KIEM TRA GIAO DICH CON MO';
GO

