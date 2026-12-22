/* =====================================================================
   HỆ QUẢN TRỊ CSDL - PHẦN PHỤ TRÁCH: TRẦN ĐỨC THIỆN (STT 5)
   File: 09_thien_td_objects.sql
   Phân hệ: Kiểm duyệt Báo cáo vi phạm (reports) + Thống kê Chart.js + Khóa bài viết

   ĐỐI TƯỢNG SQL SERVER PHỤ TRÁCH (5 CHÍNH + 1 PHỤ):
     1. Function    : dbo.fn_calc_user_reputation
     2. View        : dbo.vw_user_activity_ranking
     3. Stored Proc : dbo.sp_get_forum_dashboard_report
     4. Trigger     : dbo.trg_posts_audit_update_log
     5. Transaction : dbo.sp_tx_resolve_report
     6. Transaction : dbo.sp_tx_lock_old_posts (phụ)

   Lưu ý: Chạy sau 01_schema_9_tables.sql, 03_huy_ntg_objects.sql và 02_seed_data.sql.
   ===================================================================== */

USE ForumHQT;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================
   1. FUNCTION: dbo.fn_calc_user_reputation
   Mục đích: Tính điểm uy tín của thành viên theo công thức:
             (Số bài viết * 5) + (Số bình luận * 2) - (Số vi phạm đã duyệt * 10)
             (tối thiểu 0 điểm).
   ===================================================================== */
CREATE OR ALTER FUNCTION dbo.fn_calc_user_reputation
(
    @user_id INT
)
RETURNS INT
AS
BEGIN
    IF @user_id IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.users WHERE id = @user_id)
        RETURN 0;

    DECLARE @post_count INT = 0;
    DECLARE @comment_count INT = 0;
    DECLARE @violation_count INT = 0;

    SELECT @post_count = COUNT(*)
    FROM dbo.posts
    WHERE user_id = @user_id;

    SELECT @comment_count = COUNT(*)
    FROM dbo.comments
    WHERE user_id = @user_id;

    SELECT @violation_count = COUNT(*)
    FROM dbo.reports r
    LEFT JOIN dbo.posts p ON p.id = r.post_id
    LEFT JOIN dbo.comments c ON c.id = r.comment_id
    WHERE r.status = N'resolved'
      AND (
          (r.post_id IS NOT NULL AND p.user_id = @user_id)
          OR (r.comment_id IS NOT NULL AND c.user_id = @user_id)
      );

    DECLARE @score INT = (@post_count * 5) + (@comment_count * 2) - (@violation_count * 10);

    RETURN CASE WHEN @score < 0 THEN 0 ELSE @score END;
END;
GO

/* =====================================================================
   2. VIEW: dbo.vw_user_activity_ranking
   Mục đích: Xếp hạng thành viên theo số bài viết, bình luận, số vi phạm
             và điểm uy tín (tính qua dbo.fn_calc_user_reputation).
   ===================================================================== */
CREATE OR ALTER VIEW dbo.vw_user_activity_ranking
AS
WITH post_stats AS (
    SELECT user_id, COUNT(*) AS total_posts
    FROM dbo.posts
    GROUP BY user_id
),
comment_stats AS (
    SELECT user_id, COUNT(*) AS total_comments
    FROM dbo.comments
    GROUP BY user_id
),
violation_stats AS (
    SELECT
        COALESCE(p.user_id, c.user_id) AS target_user_id,
        COUNT(*) AS resolved_violations
    FROM dbo.reports r
    LEFT JOIN dbo.posts p ON p.id = r.post_id
    LEFT JOIN dbo.comments c ON c.id = r.comment_id
    WHERE r.status = N'resolved'
      AND COALESCE(p.user_id, c.user_id) IS NOT NULL
    GROUP BY COALESCE(p.user_id, c.user_id)
)
SELECT
    DENSE_RANK() OVER (
        ORDER BY
            dbo.fn_calc_user_reputation(u.id) DESC,
            ISNULL(ps.total_posts, 0) DESC,
            ISNULL(cs.total_comments, 0) DESC,
            u.id ASC
    ) AS activity_rank,
    u.id AS user_id,
    u.name AS user_name,
    u.email,
    r.name AS role_name,
    ISNULL(ps.total_posts, 0) AS total_posts,
    ISNULL(cs.total_comments, 0) AS total_comments,
    ISNULL(vs.resolved_violations, 0) AS violation_count,
    u.reputation AS stored_reputation,
    dbo.fn_calc_user_reputation(u.id) AS calculated_reputation,
    u.is_active
FROM dbo.users u
INNER JOIN dbo.roles r ON r.id = u.role_id
LEFT JOIN post_stats ps ON ps.user_id = u.id
LEFT JOIN comment_stats cs ON cs.user_id = u.id
LEFT JOIN violation_stats vs ON vs.target_user_id = u.id;
GO

/* =====================================================================
   3. STORED PROCEDURE: dbo.sp_get_forum_dashboard_report
   Mục đích: Trả về 2 tập dữ liệu phục vụ vẽ biểu đồ Chart.js:
             - Tập 1: Thống kê bài viết, bài khóa, bình luận theo chuyên mục
             - Tập 2: Thống kê bài viết, bình luận, báo cáo theo tháng
   ===================================================================== */
IF OBJECT_ID(N'dbo.sp_get_forum_dashboard_report', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_get_forum_dashboard_report;
GO

CREATE PROCEDURE dbo.sp_get_forum_dashboard_report
    @months INT = 6
AS
BEGIN
    SET NOCOUNT ON;

    IF @months IS NULL OR @months < 1
        SET @months = 6;
    IF @months > 24
        SET @months = 24;

    -- Tập kết quả 1: Thống kê theo chuyên mục
    SELECT
        c.id AS category_id,
        c.name AS category_name,
        COUNT(p.id) AS total_posts,
        SUM(CASE WHEN p.status = N'active' THEN 1 ELSE 0 END) AS active_posts,
        SUM(CASE WHEN p.status = N'locked' THEN 1 ELSE 0 END) AS locked_posts,
        ISNULL(SUM(p.comment_count), 0) AS total_comments
    FROM dbo.categories c
    LEFT JOIN dbo.posts p ON p.category_id = c.id
    GROUP BY c.id, c.name
    ORDER BY total_posts DESC, c.id ASC;

    -- Tập kết quả 2: Thống kê hoạt động theo tháng (trong @months tháng gần nhất)
    DECLARE @start_date DATETIME2(0) = DATEADD(MONTH, -(@months - 1), DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1));

    ;WITH months_cte AS (
        SELECT 0 AS n, DATEFROMPARTS(YEAR(@start_date), MONTH(@start_date), 1) AS month_start
        UNION ALL
        SELECT n + 1, DATEADD(MONTH, 1, month_start)
        FROM months_cte
        WHERE n + 1 < @months
    ),
    post_monthly AS (
        SELECT FORMAT(created_at, 'yyyy-MM') AS ym, COUNT(*) AS cnt
        FROM dbo.posts
        WHERE created_at >= @start_date
        GROUP BY FORMAT(created_at, 'yyyy-MM')
    ),
    comment_monthly AS (
        SELECT FORMAT(created_at, 'yyyy-MM') AS ym, COUNT(*) AS cnt
        FROM dbo.comments
        WHERE created_at >= @start_date
        GROUP BY FORMAT(created_at, 'yyyy-MM')
    ),
    report_monthly AS (
        SELECT FORMAT(created_at, 'yyyy-MM') AS ym, COUNT(*) AS cnt
        FROM dbo.reports
        WHERE created_at >= @start_date
        GROUP BY FORMAT(created_at, 'yyyy-MM')
    )
    SELECT
        FORMAT(m.month_start, 'yyyy-MM') AS month_label,
        ISNULL(pm.cnt, 0) AS post_count,
        ISNULL(cm.cnt, 0) AS comment_count,
        ISNULL(rm.cnt, 0) AS report_count
    FROM months_cte m
    LEFT JOIN post_monthly pm ON pm.ym = FORMAT(m.month_start, 'yyyy-MM')
    LEFT JOIN comment_monthly cm ON cm.ym = FORMAT(m.month_start, 'yyyy-MM')
    LEFT JOIN report_monthly rm ON rm.ym = FORMAT(m.month_start, 'yyyy-MM')
    ORDER BY month_label ASC
    OPTION (MAXRECURSION 36);
END;
GO

/* =====================================================================
   4. TRIGGER: dbo.trg_posts_audit_update_log
   Mục đích: AFTER UPDATE trên dbo.posts — tự động lưu tiêu đề, nội dung
             và trạng thái cũ -> mới vào dbo.audit_logs khi có thay đổi.
             (Xử lý set-based cho nhiều dòng cùng lúc.)
   ===================================================================== */
CREATE OR ALTER TRIGGER dbo.trg_posts_audit_update_log
ON dbo.posts
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN deleted d ON d.id = i.id
        WHERE ISNULL(i.title, N'') <> ISNULL(d.title, N'')
           OR ISNULL(i.content, N'') <> ISNULL(d.content, N'')
           OR ISNULL(i.status, N'') <> ISNULL(d.status, N'')
    )
    BEGIN
        RETURN;
    END

    INSERT INTO dbo.audit_logs (
        user_id,
        action,
        target_table,
        target_id,
        old_value,
        new_value,
        description,
        created_at
    )
    SELECT
        i.user_id,
        CASE
            WHEN i.status <> d.status AND i.status = N'locked' THEN N'LOCK_POST'
            WHEN i.status <> d.status AND d.status = N'locked' AND i.status = N'active' THEN N'UNLOCK_POST'
            ELSE N'UPDATE_POST'
        END AS action,
        N'posts',
        i.id,
        CONCAT(
            N'{"title":"', REPLACE(LEFT(d.title, 120), N'"', N'\"'),
            N'","status":"', d.status,
            N'","content_preview":"', REPLACE(LEFT(d.content, 120), N'"', N'\"'), N'"}'
        ),
        CONCAT(
            N'{"title":"', REPLACE(LEFT(i.title, 120), N'"', N'\"'),
            N'","status":"', i.status,
            N'","content_preview":"', REPLACE(LEFT(i.content, 120), N'"', N'\"'), N'"}'
        ),
        CASE
            WHEN i.status <> d.status THEN CONCAT(N'Đổi trạng thái bài #', i.id, N': ', d.status, N' -> ', i.status)
            ELSE CONCAT(N'Cập nhật nội dung/tiêu đề bài #', i.id)
        END,
        SYSDATETIME()
    FROM inserted i
    INNER JOIN deleted d ON d.id = i.id
    WHERE ISNULL(i.title, N'') <> ISNULL(d.title, N'')
       OR ISNULL(i.content, N'') <> ISNULL(d.content, N'')
       OR ISNULL(i.status, N'') <> ISNULL(d.status, N'');
END;
GO

/* =====================================================================
   5. TRANSACTION SP (CHÍNH): dbo.sp_tx_resolve_report
   Mục đích: Duyệt báo cáo vi phạm nguyên tử:
             - Kiểm tra báo cáo tồn tại và đang ở trạng thái 'pending'
             - Nếu 'resolved': cập nhật report, khóa bài viết (status = 'locked'),
               trừ uy tín tác giả, và ghi nhận audit_logs
             - Nếu 'rejected': đánh dấu từ chối + ghi audit_logs
             - Lỗi bất kỳ -> ROLLBACK toàn bộ, ném lỗi bằng THROW
   ===================================================================== */
IF OBJECT_ID(N'dbo.sp_tx_resolve_report', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_tx_resolve_report;
GO

CREATE PROCEDURE dbo.sp_tx_resolve_report
    @report_id     INT,
    @actor_user_id INT = NULL,
    @decision      NVARCHAR(20) = N'resolved',
    @penalty       INT = 10,
    @note          NVARCHAR(500) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @decision NOT IN (N'resolved', N'rejected')
    BEGIN
        THROW 51400, N'Quyết định xử lý không hợp lệ (chỉ nhận resolved hoặc rejected). Giao tác đã được ROLLBACK.', 1;
    END

    IF @penalty IS NULL OR @penalty < 0
    BEGIN
        THROW 51401, N'Điểm phạt uy tín không hợp lệ. Giao tác đã được ROLLBACK.', 1;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @post_id INT;
        DECLARE @comment_id INT;
        DECLARE @current_status NVARCHAR(20);
        DECLARE @reason NVARCHAR(500);

        SELECT
            @post_id = r.post_id,
            @comment_id = r.comment_id,
            @current_status = r.status,
            @reason = r.reason
        FROM dbo.reports r WITH (UPDLOCK, HOLDLOCK)
        WHERE r.id = @report_id;

        IF @current_status IS NULL
        BEGIN
            THROW 51402, N'Báo cáo vi phạm không tồn tại. Giao tác đã được ROLLBACK.', 1;
        END

        IF @current_status <> N'pending'
        BEGIN
            THROW 51403, N'Báo cáo vi phạm này đã được xử lý trước đó. Giao tác đã được ROLLBACK.', 1;
        END

        IF @actor_user_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM dbo.users WHERE id = @actor_user_id)
        BEGIN
            THROW 51404, N'Người xử lý không tồn tại. Giao tác đã được ROLLBACK.', 1;
        END

        DECLARE @author_id INT = NULL;
        DECLARE @old_post_status NVARCHAR(20) = NULL;
        DECLARE @new_post_status NVARCHAR(20) = NULL;
        DECLARE @new_reputation INT = NULL;

        IF @post_id IS NOT NULL
        BEGIN
            SELECT
                @author_id = p.user_id,
                @old_post_status = p.status
            FROM dbo.posts p WITH (UPDLOCK, HOLDLOCK)
            WHERE p.id = @post_id;
        END
        ELSE IF @comment_id IS NOT NULL
        BEGIN
            SELECT @author_id = c.user_id
            FROM dbo.comments c WITH (UPDLOCK, HOLDLOCK)
            WHERE c.id = @comment_id;
        END

        -- Cập nhật trạng thái báo cáo
        UPDATE dbo.reports
        SET
            status = @decision,
            resolved_by = @actor_user_id,
            resolved_at = SYSDATETIME(),
            updated_at = SYSDATETIME()
        WHERE id = @report_id;

        IF @decision = N'resolved'
        BEGIN
            -- Khóa bài viết nếu báo cáo gắn với bài viết (kích hoạt luôn trg_posts_audit_update_log)
            IF @post_id IS NOT NULL
            BEGIN
                UPDATE dbo.posts
                SET
                    status = N'locked',
                    updated_at = SYSDATETIME()
                WHERE id = @post_id;

                SET @new_post_status = N'locked';
            END

            -- Trừ điểm uy tín của tác giả vi phạm
            IF @author_id IS NOT NULL AND @penalty > 0
            BEGIN
                UPDATE dbo.users
                SET
                    reputation = CASE WHEN reputation >= @penalty THEN reputation - @penalty ELSE 0 END,
                    updated_at = SYSDATETIME()
                WHERE id = @author_id;

                SELECT @new_reputation = reputation FROM dbo.users WHERE id = @author_id;
            END
        END

        -- Ghi nhật ký xử lý báo cáo
        DECLARE @desc NVARCHAR(500) = CONCAT(
            N'Xử lý báo cáo #', @report_id,
            N' (', @decision, N')',
            CASE WHEN @post_id IS NOT NULL THEN CONCAT(N' | Bài #', @post_id) ELSE N'' END,
            CASE WHEN @decision = N'resolved' AND @penalty > 0 THEN CONCAT(N' | Trừ ', @penalty, N' uy tín') ELSE N'' END,
            CASE WHEN @note IS NOT NULL AND LEN(LTRIM(RTRIM(@note))) > 0 THEN CONCAT(N' | Ghi chú: ', LTRIM(RTRIM(@note))) ELSE N'' END
        );

        INSERT INTO dbo.audit_logs (
            user_id,
            action,
            target_table,
            target_id,
            old_value,
            new_value,
            description,
            created_at
        )
        VALUES (
            @actor_user_id,
            CASE WHEN @decision = N'resolved' THEN N'RESOLVE_REPORT' ELSE N'REJECT_REPORT' END,
            N'reports',
            @report_id,
            CONCAT(N'{"status":"pending","post_status":"', ISNULL(@old_post_status, N'none'), N'"}'),
            CONCAT(N'{"status":"', @decision, N'","post_status":"', ISNULL(@new_post_status, ISNULL(@old_post_status, N'none')), N'"}'),
            @desc,
            SYSDATETIME()
        );

        COMMIT TRANSACTION;

        SELECT
            @report_id AS report_id,
            @decision AS decision,
            @post_id AS post_id,
            ISNULL(@new_post_status, @old_post_status) AS post_status,
            @author_id AS author_id,
            @new_reputation AS author_reputation,
            @desc AS message;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

/* =====================================================================
   6. TRANSACTION SP (PHỤ): dbo.sp_tx_lock_old_posts
   Mục đích: Khóa hàng loạt các bài viết đang active nhưng đã cũ hơn
             @days_old ngày trong 1 giao tác nguyên tử + ghi audit_logs.
   ===================================================================== */
IF OBJECT_ID(N'dbo.sp_tx_lock_old_posts', N'P') IS NOT NULL
    DROP PROCEDURE dbo.sp_tx_lock_old_posts;
GO

CREATE PROCEDURE dbo.sp_tx_lock_old_posts
    @days_old      INT = 30,
    @actor_user_id INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @days_old IS NULL OR @days_old < 1
    BEGIN
        THROW 51405, N'Số ngày không hợp lệ (phải >= 1). Giao tác đã được ROLLBACK.', 1;
    END

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @cutoff DATETIME2(0) = DATEADD(DAY, -@days_old, SYSDATETIME());
        DECLARE @locked_count INT = 0;

        UPDATE dbo.posts
        SET
            status = N'locked',
            updated_at = SYSDATETIME()
        WHERE status = N'active'
          AND created_at < @cutoff;

        SET @locked_count = @@ROWCOUNT;

        INSERT INTO dbo.audit_logs (
            user_id,
            action,
            target_table,
            target_id,
            old_value,
            new_value,
            description,
            created_at
        )
        VALUES (
            @actor_user_id,
            N'LOCK_OLD_POSTS',
            N'posts',
            NULL,
            N'{"status":"active"}',
            CONCAT(N'{"status":"locked","locked_count":', @locked_count, N'}'),
            CONCAT(N'Khóa tự động ', @locked_count, N' bài viết cũ hơn ', @days_old, N' ngày.'),
            SYSDATETIME()
        );

        COMMIT TRANSACTION;

        SELECT
            @locked_count AS locked_count,
            @days_old AS days_old,
            CONCAT(N'Đã khóa ', @locked_count, N' bài viết cũ hơn ', @days_old, N' ngày.') AS message;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

PRINT N'Đã tạo xong các đối tượng SQL Server của Trần Đức Thiện.';
GO
