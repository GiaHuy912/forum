<?php

namespace App\Services;

use App\Models\AuditLog;
use App\Models\Category;
use App\Models\Comment;
use App\Models\Post;
use App\Models\Report;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use PDO;
use RuntimeException;

/**
 * Tầng dịch vụ tích hợp 5 đối tượng SQL Server của Trần Đức Thiện (STT 5):
 *   1. Function    : dbo.fn_calc_user_reputation
 *   2. View        : dbo.vw_user_activity_ranking
 *   3. Stored Proc : dbo.sp_get_forum_dashboard_report
 *   4. Trigger     : dbo.trg_posts_audit_update_log
 *   5. Transaction : dbo.sp_tx_resolve_report (+ phụ: dbo.sp_tx_lock_old_posts)
 *
 * Khi DB_CONNECTION=sqlsrv: gọi trực tiếp các đối tượng thật trong SQL Server.
 * Khi chạy SQLite cục bộ: mô phỏng chính xác cùng logic trong DB::transaction.
 */
class ModerationAnalyticsService
{
    public function isSqlServer(): bool
    {
        return DB::getDriverName() === 'sqlsrv';
    }

    public function getDriverLabel(): string
    {
        return $this->isSqlServer()
            ? 'SQL Server (gọi trực tiếp View / Function / SP / Trigger / Transaction)'
            : 'SQLite cục bộ (chế độ tương thích — SQL Server objects tại database/sql/07_thien_td_objects.sql)';
    }

    /**
     * Lấy số liệu biểu đồ Chart.js (qua sp_get_forum_dashboard_report trên SQL Server).
     */
    public function getDashboardAnalytics(int $months = 6): array
    {
        $months = max(1, min(24, $months));

        if ($this->isSqlServer()) {
            $pdo = DB::connection()->getPdo();
            $stmt = $pdo->prepare('EXEC dbo.sp_get_forum_dashboard_report @months = ?');
            $stmt->execute([$months]);

            $categoryStats = collect($stmt->fetchAll(PDO::FETCH_OBJ))->map(fn ($row) => (object) [
                'category_id' => (int) $row->category_id,
                'category_name' => $row->category_name,
                'total_posts' => (int) $row->total_posts,
                'active_posts' => (int) $row->active_posts,
                'locked_posts' => (int) $row->locked_posts,
                'total_comments' => (int) $row->total_comments,
            ]);

            $monthlyStats = collect();
            if ($stmt->nextRowset()) {
                $monthlyStats = collect($stmt->fetchAll(PDO::FETCH_OBJ))->map(fn ($row) => (object) [
                    'month_label' => $row->month_label,
                    'post_count' => (int) $row->post_count,
                    'comment_count' => (int) $row->comment_count,
                    'report_count' => (int) $row->report_count,
                ]);
            }

            return [
                'categories' => $categoryStats,
                'monthly' => $monthlyStats,
            ];
        }

        // Chế độ SQLite tương thích
        $categoryStats = Category::orderBy('id')->get()->map(function ($cat) {
            $totalPosts = Post::where('category_id', $cat->id)->count();
            $activePosts = Post::where('category_id', $cat->id)->where('status', 'active')->count();
            $lockedPosts = Post::where('category_id', $cat->id)->where('status', 'locked')->count();
            $totalComments = (int) Post::where('category_id', $cat->id)->sum('comment_count');

            return (object) [
                'category_id' => (int) $cat->id,
                'category_name' => $cat->name,
                'total_posts' => $totalPosts,
                'active_posts' => $activePosts,
                'locked_posts' => $lockedPosts,
                'total_comments' => $totalComments,
            ];
        })->sortByDesc('total_posts')->values();

        $monthlyStats = collect();
        $start = now()->startOfMonth()->subMonths($months - 1);
        for ($i = 0; $i < $months; $i++) {
            $monthStart = $start->copy()->addMonths($i);
            $monthEnd = $monthStart->copy()->endOfMonth();
            $label = $monthStart->format('Y-m');

            $monthlyStats->push((object) [
                'month_label' => $label,
                'post_count' => Post::whereBetween('created_at', [$monthStart, $monthEnd])->count(),
                'comment_count' => Comment::whereBetween('created_at', [$monthStart, $monthEnd])->count(),
                'report_count' => Report::whereBetween('created_at', [$monthStart, $monthEnd])->count(),
            ]);
        }

        return [
            'categories' => $categoryStats,
            'monthly' => $monthlyStats,
        ];
    }

    /**
     * Bảng xếp hạng thành viên (qua vw_user_activity_ranking & fn_calc_user_reputation).
     */
    public function getUserActivityRanking(): Collection
    {
        if ($this->isSqlServer()) {
            return collect(DB::select(
                'SELECT activity_rank, user_id, user_name, email, role_name,
                        total_posts, total_comments, violation_count,
                        stored_reputation, calculated_reputation, is_active
                 FROM dbo.vw_user_activity_ranking
                 ORDER BY activity_rank ASC'
            ))->map(fn ($row) => (object) [
                'activity_rank' => (int) $row->activity_rank,
                'user_id' => (int) $row->user_id,
                'user_name' => $row->user_name,
                'email' => $row->email,
                'role_name' => $row->role_name,
                'total_posts' => (int) $row->total_posts,
                'total_comments' => (int) $row->total_comments,
                'violation_count' => (int) $row->violation_count,
                'stored_reputation' => (int) $row->stored_reputation,
                'calculated_reputation' => (int) $row->calculated_reputation,
            ]);
        }

        $postCounts = DB::table('posts')->select('user_id', DB::raw('COUNT(*) as cnt'))->groupBy('user_id')->pluck('cnt', 'user_id');
        $commentCounts = DB::table('comments')->select('user_id', DB::raw('COUNT(*) as cnt'))->groupBy('user_id')->pluck('cnt', 'user_id');

        $postViolations = DB::table('reports as r')
            ->join('posts as p', 'p.id', '=', 'r.post_id')
            ->where('r.status', 'resolved')
            ->select('p.user_id', DB::raw('COUNT(*) as cnt'))
            ->groupBy('p.user_id')
            ->pluck('cnt', 'user_id');

        $rows = User::orderBy('id')->get()->map(function ($u) use ($postCounts, $commentCounts, $postViolations) {
            $posts = (int) ($postCounts[$u->id] ?? 0);
            $comments = (int) ($commentCounts[$u->id] ?? 0);
            $violations = (int) ($postViolations[$u->id] ?? 0);
            $calcRep = max(0, ($posts * 5) + ($comments * 2) - ($violations * 10));

            return (object) [
                'user_id' => (int) $u->id,
                'user_name' => $u->name,
                'email' => $u->email,
                'role_name' => $u->role ?? 'user',
                'total_posts' => $posts,
                'total_comments' => $comments,
                'violation_count' => $violations,
                'stored_reputation' => (int) ($u->reputation ?? 0),
                'calculated_reputation' => $calcRep,
            ];
        })->sortBy([
            ['calculated_reputation', 'desc'],
            ['total_posts', 'desc'],
            ['total_comments', 'desc'],
            ['user_id', 'asc'],
        ])->values();

        return $rows->map(function ($row, $idx) {
            $row->activity_rank = $idx + 1;

            return $row;
        });
    }

    /**
     * Khóa / mở khóa bài viết.
     * Trên SQL Server: Trigger trg_posts_audit_update_log tự động ghi audit_logs (cũ -> mới).
     */
    public function togglePostLock(int $postId, ?int $actorUserId): array
    {
        if ($this->isSqlServer()) {
            $post = Post::find($postId);
            if (! $post) {
                throw new RuntimeException('Bài viết không tồn tại.');
            }
            $oldStatus = $post->status ?? 'active';
            $newStatus = $oldStatus === 'locked' ? 'active' : 'locked';
            $post->status = $newStatus;
            $post->save();

            return [
                'post_id' => $postId,
                'old_status' => $oldStatus,
                'new_status' => $newStatus,
                'message' => "Đã đổi trạng thái bài #{$postId} từ {$oldStatus} sang {$newStatus} (Trigger trg_posts_audit_update_log đã ghi log).",
            ];
        }

        return DB::transaction(function () use ($postId, $actorUserId) {
            $post = Post::where('id', $postId)->lockForUpdate()->first();
            if (! $post) {
                throw new RuntimeException('Bài viết không tồn tại.');
            }

            $oldStatus = $post->status ?? 'active';
            $newStatus = $oldStatus === 'locked' ? 'active' : 'locked';
            $post->status = $newStatus;
            $post->save();

            AuditLog::create([
                'user_id' => $actorUserId ?? $post->user_id,
                'action' => $newStatus === 'locked' ? 'LOCK_POST' : 'UNLOCK_POST',
                'target_table' => 'posts',
                'target_id' => $post->id,
                'old_value' => json_encode([
                    'title' => mb_substr((string) $post->title, 0, 120),
                    'status' => $oldStatus,
                ], JSON_UNESCAPED_UNICODE),
                'new_value' => json_encode([
                    'title' => mb_substr((string) $post->title, 0, 120),
                    'status' => $newStatus,
                ], JSON_UNESCAPED_UNICODE),
                'description' => "Đổi trạng thái bài #{$post->id}: {$oldStatus} -> {$newStatus}",
                'created_at' => now(),
            ]);

            return [
                'post_id' => (int) $post->id,
                'old_status' => $oldStatus,
                'new_status' => $newStatus,
                'message' => "Đã đổi trạng thái bài #{$post->id} từ {$oldStatus} sang {$newStatus} và ghi audit_logs.",
            ];
        });
    }

    /**
     * Duyệt/Từ chối báo cáo vi phạm nguyên tử (gọi sp_tx_resolve_report trên SQL Server).
     *
     * @throws RuntimeException Khi dữ liệu không hợp lệ (đã ROLLBACK toàn bộ).
     */
    public function resolveReport(
        int $reportId,
        ?int $actorUserId,
        string $decision = 'resolved',
        int $penalty = 10,
        ?string $note = null
    ): array {
        $note = trim((string) $note);
        $note = $note !== '' ? mb_substr($note, 0, 500) : null;

        if (! in_array($decision, ['resolved', 'rejected'], true)) {
            throw new RuntimeException('Quyết định xử lý không hợp lệ. Giao tác đã được ROLLBACK.');
        }

        if ($penalty < 0) {
            throw new RuntimeException('Điểm phạt uy tín không hợp lệ. Giao tác đã được ROLLBACK.');
        }

        if ($this->isSqlServer()) {
            try {
                $rows = DB::select(
                    'EXEC dbo.sp_tx_resolve_report @report_id = ?, @actor_user_id = ?, @decision = ?, @penalty = ?, @note = ?',
                    [$reportId, $actorUserId, $decision, $penalty, $note]
                );
                $row = $rows[0] ?? null;

                return [
                    'report_id' => $reportId,
                    'decision' => $row->decision ?? $decision,
                    'post_id' => $row->post_id ?? null,
                    'post_status' => $row->post_status ?? null,
                    'author_id' => $row->author_id ?? null,
                    'author_reputation' => $row->author_reputation ?? null,
                    'message' => $row->message ?? 'Đã xử lý báo cáo vi phạm.',
                ];
            } catch (\Throwable $e) {
                throw new RuntimeException($this->extractSqlServerMessage($e->getMessage()), 0, $e);
            }
        }

        return DB::transaction(function () use ($reportId, $actorUserId, $decision, $penalty, $note) {
            $report = Report::where('id', $reportId)->lockForUpdate()->first();
            if (! $report) {
                throw new RuntimeException("Báo cáo vi phạm #{$reportId} không tồn tại. Giao tác đã được ROLLBACK.");
            }

            if ($report->status !== 'pending') {
                throw new RuntimeException("Báo cáo #{$reportId} đã được xử lý trước đó ({$report->status}). Giao tác đã được ROLLBACK.");
            }

            $oldPostStatus = null;
            $newPostStatus = null;
            $authorId = null;
            $newReputation = null;

            if ($report->post_id) {
                $post = Post::where('id', $report->post_id)->lockForUpdate()->first();
                if ($post) {
                    $authorId = (int) $post->user_id;
                    $oldPostStatus = $post->status ?? 'active';
                }
            } elseif ($report->comment_id) {
                $comment = Comment::where('id', $report->comment_id)->lockForUpdate()->first();
                if ($comment) {
                    $authorId = (int) $comment->user_id;
                }
            }

            $report->status = $decision;
            $report->resolved_by = $actorUserId;
            $report->resolved_at = now();
            $report->save();

            if ($decision === 'resolved') {
                if ($report->post_id && isset($post)) {
                    $post->status = 'locked';
                    $post->save();
                    $newPostStatus = 'locked';

                    if ($oldPostStatus !== 'locked') {
                        AuditLog::create([
                            'user_id' => $actorUserId ?? $post->user_id,
                            'action' => 'LOCK_POST',
                            'target_table' => 'posts',
                            'target_id' => $post->id,
                            'old_value' => json_encode(['status' => $oldPostStatus], JSON_UNESCAPED_UNICODE),
                            'new_value' => json_encode(['status' => 'locked'], JSON_UNESCAPED_UNICODE),
                            'description' => "Đổi trạng thái bài #{$post->id}: {$oldPostStatus} -> locked",
                            'created_at' => now(),
                        ]);
                    }
                }

                if ($authorId && $penalty > 0) {
                    $author = User::where('id', $authorId)->lockForUpdate()->first();
                    if ($author) {
                        $author->reputation = max(0, (int) ($author->reputation ?? 0) - $penalty);
                        $author->save();
                        $newReputation = (int) $author->reputation;
                    }
                }
            }

            $desc = "Xử lý báo cáo #{$reportId} ({$decision})"
                .($report->post_id ? " | Bài #{$report->post_id}" : '')
                .($decision === 'resolved' && $penalty > 0 ? " | Trừ {$penalty} uy tín" : '')
                .($note !== null ? " | Ghi chú: {$note}" : '');

            AuditLog::create([
                'user_id' => $actorUserId,
                'action' => $decision === 'resolved' ? 'RESOLVE_REPORT' : 'REJECT_REPORT',
                'target_table' => 'reports',
                'target_id' => $report->id,
                'old_value' => json_encode(['status' => 'pending', 'post_status' => $oldPostStatus ?? 'none'], JSON_UNESCAPED_UNICODE),
                'new_value' => json_encode(['status' => $decision, 'post_status' => $newPostStatus ?? ($oldPostStatus ?? 'none')], JSON_UNESCAPED_UNICODE),
                'description' => $desc,
                'created_at' => now(),
            ]);

            return [
                'report_id' => (int) $report->id,
                'decision' => $decision,
                'post_id' => $report->post_id ? (int) $report->post_id : null,
                'post_status' => $newPostStatus ?? $oldPostStatus,
                'author_id' => $authorId,
                'author_reputation' => $newReputation,
                'message' => $desc,
            ];
        });
    }

    /**
     * Khóa hàng loạt bài viết cũ hơn N ngày (gọi sp_tx_lock_old_posts trên SQL Server).
     */
    public function lockOldPosts(int $daysOld = 30, ?int $actorUserId = null): array
    {
        if ($daysOld < 1) {
            throw new RuntimeException('Số ngày phải >= 1. Giao tác đã được ROLLBACK.');
        }

        if ($this->isSqlServer()) {
            try {
                $rows = DB::select(
                    'EXEC dbo.sp_tx_lock_old_posts @days_old = ?, @actor_user_id = ?',
                    [$daysOld, $actorUserId]
                );
                $row = $rows[0] ?? null;

                return [
                    'locked_count' => (int) ($row->locked_count ?? 0),
                    'days_old' => $daysOld,
                    'message' => $row->message ?? "Đã khóa bài viết cũ hơn {$daysOld} ngày.",
                ];
            } catch (\Throwable $e) {
                throw new RuntimeException($this->extractSqlServerMessage($e->getMessage()), 0, $e);
            }
        }

        return DB::transaction(function () use ($daysOld, $actorUserId) {
            $cutoff = now()->subDays($daysOld);
            $lockedCount = Post::where('status', 'active')
                ->where('created_at', '<', $cutoff)
                ->update(['status' => 'locked', 'updated_at' => now()]);

            AuditLog::create([
                'user_id' => $actorUserId,
                'action' => 'LOCK_OLD_POSTS',
                'target_table' => 'posts',
                'target_id' => null,
                'old_value' => json_encode(['status' => 'active'], JSON_UNESCAPED_UNICODE),
                'new_value' => json_encode(['status' => 'locked', 'locked_count' => $lockedCount], JSON_UNESCAPED_UNICODE),
                'description' => "Khóa tự động {$lockedCount} bài viết cũ hơn {$daysOld} ngày.",
                'created_at' => now(),
            ]);

            return [
                'locked_count' => $lockedCount,
                'days_old' => $daysOld,
                'message' => "Đã khóa {$lockedCount} bài viết cũ hơn {$daysOld} ngày.",
            ];
        });
    }

    public function getReports(?string $status = null): Collection
    {
        return Report::with(['post.user', 'comment.user', 'reporter', 'resolver'])
            ->when($status && in_array($status, ['pending', 'resolved', 'rejected'], true), fn ($q) => $q->where('status', $status))
            ->orderByRaw("CASE WHEN status = 'pending' THEN 0 ELSE 1 END")
            ->orderByDesc('id')
            ->get();
    }

    public function getAuditLogs(int $limit = 30): Collection
    {
        return AuditLog::with('user')
            ->orderByDesc('id')
            ->limit($limit)
            ->get();
    }

    private function extractSqlServerMessage(string $raw): string
    {
        if (preg_match('/\[SQL Server\](.+?)(\(Connection:|$)/su', $raw, $m)) {
            return trim($m[1]);
        }

        return $raw;
    }
}
