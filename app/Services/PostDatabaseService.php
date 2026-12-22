<?php

namespace App\Services;

use App\Models\AuditLog;
use App\Models\Category;
use App\Models\Comment;
use App\Models\Post;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Pagination\LengthAwarePaginator;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use RuntimeException;

/**
 * Tầng dịch vụ tích hợp 5 đối tượng SQL Server của Nguyễn Thạc Gia Huy:
 *   1. View        : dbo.vw_post_overview
 *   2. Function    : dbo.fn_count_posts_in_category
 *   3. Stored Proc : dbo.sp_search_posts
 *   4. Trigger     : dbo.trg_posts_sync_category_count
 *   5. Transaction : dbo.sp_tx_transfer_post_category
 *
 * Khi DB_CONNECTION=sqlsrv: gọi trực tiếp các đối tượng thật trong SQL Server.
 * Khi chạy SQLite cục bộ (chưa cài pdo_sqlsrv): mô phỏng chính xác cùng logic
 * trong DB::transaction để giao diện demo hoạt động mượt mà trên mọi máy.
 */
class PostDatabaseService
{
    public function isSqlServer(): bool
    {
        return DB::getDriverName() === 'sqlsrv';
    }

    public function getDriverLabel(): string
    {
        return $this->isSqlServer()
            ? 'SQL Server (gọi trực tiếp View / Function / SP / Trigger / Transaction)'
            : 'SQLite cục bộ (chế độ tương thích — SQL Server objects đã kiểm thử tại database/sql/)';
    }

    /**
     * Tìm kiếm, lọc và phân trang bài viết (qua sp_search_posts trên SQL Server).
     */
    public function searchPosts(
        ?string $keyword,
        ?int $categoryId,
        ?string $status,
        int $page = 1,
        int $perPage = 10
    ): LengthAwarePaginator {
        $keyword = trim((string) $keyword);
        $keyword = $keyword !== '' ? $keyword : null;
        $status = trim((string) $status);
        $status = in_array($status, ['active', 'locked', 'hidden'], true) ? $status : null;
        $page = max(1, $page);
        $perPage = max(1, min(100, $perPage));

        if ($this->isSqlServer()) {
            $rows = DB::select(
                'EXEC dbo.sp_search_posts @keyword = ?, @category_id = ?, @status = ?, @page = ?, @page_size = ?',
                [$keyword, $categoryId, $status, $page, $perPage]
            );

            $total = ! empty($rows) ? (int) $rows[0]->total_count : 0;

            $items = collect($rows)->map(function ($row) {
                return (object) [
                    'id' => (int) $row->post_id,
                    'title' => $row->title,
                    'excerpt' => $row->excerpt,
                    'status' => $row->status,
                    'user_id' => (int) $row->user_id,
                    'author_name' => $row->author_name,
                    'author_role' => $row->author_role,
                    'category_id' => $row->category_id !== null ? (int) $row->category_id : null,
                    'category_name' => $row->category_name,
                    'category_post_count' => (int) $row->category_post_count,
                    'comment_count' => (int) $row->comment_count,
                    'created_at' => $row->created_at ? Carbon::parse($row->created_at) : null,
                ];
            });

            return new LengthAwarePaginator(
                $items,
                $total,
                $perPage,
                $page,
                [
                    'path' => request()->url(),
                    'query' => request()->query(),
                ]
            );
        }

        // Chế độ SQLite tương thích
        $query = DB::table('posts as p')
            ->join('users as u', 'u.id', '=', 'p.user_id')
            ->leftJoin('categories as c', 'c.id', '=', 'p.category_id')
            ->leftJoin(
                DB::raw('(SELECT post_id, COUNT(*) as actual_comment_count FROM comments GROUP BY post_id) as cm'),
                'cm.post_id',
                '=',
                'p.id'
            )
            ->select([
                'p.id',
                'p.title',
                'p.content',
                'p.status',
                'p.user_id',
                'u.name as author_name',
                'u.role as author_role',
                'p.category_id',
                DB::raw("COALESCE(c.name, 'Chưa phân loại') as category_name"),
                DB::raw('COALESCE(c.post_count, 0) as category_post_count'),
                DB::raw('COALESCE(cm.actual_comment_count, 0) as comment_count'),
                'p.created_at',
            ])
            ->when($categoryId !== null, fn ($q) => $q->where('p.category_id', $categoryId))
            ->when($status !== null, fn ($q) => $q->where('p.status', $status))
            ->when($keyword !== null, function ($q) use ($keyword) {
                $like = "%{$keyword}%";
                $q->where(function ($sub) use ($like) {
                    $sub->where('p.title', 'like', $like)
                        ->orWhere('p.content', 'like', $like)
                        ->orWhere('u.name', 'like', $like);
                });
            })
            ->orderByDesc('p.created_at')
            ->orderByDesc('p.id');

        $paginator = $query->paginate($perPage, ['*'], 'page', $page)->withQueryString();

        $paginator->getCollection()->transform(function ($row) {
            return (object) [
                'id' => (int) $row->id,
                'title' => $row->title,
                'excerpt' => mb_substr((string) $row->content, 0, 160),
                'status' => $row->status ?? 'active',
                'user_id' => (int) $row->user_id,
                'author_name' => $row->author_name,
                'author_role' => $row->author_role ?? 'user',
                'category_id' => $row->category_id !== null ? (int) $row->category_id : null,
                'category_name' => $row->category_name,
                'category_post_count' => (int) $row->category_post_count,
                'comment_count' => (int) $row->comment_count,
                'created_at' => $row->created_at ? Carbon::parse($row->created_at) : null,
            ];
        });

        return $paginator;
    }

    /**
     * Lấy danh sách chuyên mục kèm stored post_count và giá trị đối chiếu
     * từ fn_count_posts_in_category(id).
     */
    public function getCategoryCounts(): Collection
    {
        if ($this->isSqlServer()) {
            return collect(DB::select(
                'SELECT id, name, description, post_count AS stored_post_count, dbo.fn_count_posts_in_category(id) AS actual_post_count, updated_at
                 FROM dbo.categories
                 ORDER BY id'
            ))->map(function ($row) {
                $stored = (int) $row->stored_post_count;
                $actual = (int) $row->actual_post_count;

                return (object) [
                    'id' => (int) $row->id,
                    'name' => $row->name,
                    'description' => $row->description,
                    'stored_post_count' => $stored,
                    'actual_post_count' => $actual,
                    'is_synced' => $stored === $actual,
                    'updated_at' => $row->updated_at ? Carbon::parse($row->updated_at) : null,
                ];
            });
        }

        $actualCounts = DB::table('posts')
            ->select('category_id', DB::raw('COUNT(*) as total'))
            ->whereNotNull('category_id')
            ->groupBy('category_id')
            ->pluck('total', 'category_id');

        return Category::orderBy('id')->get()->map(function ($category) use ($actualCounts) {
            $stored = (int) ($category->post_count ?? 0);
            $actual = (int) ($actualCounts[$category->id] ?? 0);

            return (object) [
                'id' => (int) $category->id,
                'name' => $category->name,
                'description' => $category->description,
                'stored_post_count' => $stored,
                'actual_post_count' => $actual,
                'is_synced' => $stored === $actual,
                'updated_at' => $category->updated_at,
            ];
        });
    }

    /**
     * Số liệu cho trang Tổng quan Admin.
     */
    public function getDashboardData(): array
    {
        $categories = $this->getCategoryCounts();

        if ($this->isSqlServer()) {
            $recentPosts = collect(DB::select(
                'SELECT TOP 8 post_id, title, status, author_name, category_name, comment_count, created_at
                 FROM dbo.vw_post_overview
                 ORDER BY created_at DESC, post_id DESC'
            ))->map(fn ($row) => (object) [
                'id' => (int) $row->post_id,
                'title' => $row->title,
                'status' => $row->status,
                'author_name' => $row->author_name,
                'category_name' => $row->category_name,
                'comment_count' => (int) $row->comment_count,
                'created_at' => $row->created_at ? Carbon::parse($row->created_at) : null,
            ]);
        } else {
            $recentPosts = $this->searchPosts(null, null, null, 1, 8)->getCollection();
        }

        $recentTransfers = AuditLog::with('user')
            ->where('action', 'TRANSFER_POST_CATEGORY')
            ->orderByDesc('id')
            ->limit(8)
            ->get();

        return [
            'stats' => [
                'posts' => Post::count(),
                'categories' => Category::count(),
                'users' => User::count(),
                'comments' => Comment::count(),
                'locked_posts' => Post::where('status', 'locked')->count(),
                'transfers' => AuditLog::where('action', 'TRANSFER_POST_CATEGORY')->count(),
            ],
            'categories' => $categories,
            'recentPosts' => $recentPosts,
            'recentTransfers' => $recentTransfers,
            'isSqlServer' => $this->isSqlServer(),
            'driverLabel' => $this->getDriverLabel(),
        ];
    }

    /**
     * Chuyển bài viết sang chuyên mục khác (gọi sp_tx_transfer_post_category trên SQL Server).
     *
     * @throws RuntimeException Khi dữ liệu không hợp lệ (đã ROLLBACK toàn bộ).
     */
    public function transferPostCategory(int $postId, int $newCategoryId, ?int $actorUserId, ?string $note = null): array
    {
        $note = trim((string) $note);
        $note = $note !== '' ? mb_substr($note, 0, 500) : null;

        if ($this->isSqlServer()) {
            try {
                $result = DB::select(
                    'EXEC dbo.sp_tx_transfer_post_category @post_id = ?, @new_category_id = ?, @actor_user_id = ?, @note = ?',
                    [$postId, $newCategoryId, $actorUserId, $note]
                );

                $row = $result[0] ?? null;

                return [
                    'post_id' => $postId,
                    'old_category_name' => $row->old_category_name ?? 'N/A',
                    'old_category_post_count' => (int) ($row->old_category_post_count ?? 0),
                    'new_category_name' => $row->new_category_name ?? 'N/A',
                    'new_category_post_count' => (int) ($row->new_category_post_count ?? 0),
                    'message' => $row->message ?? 'Chuyển chuyên mục thành công.',
                ];
            } catch (\Throwable $e) {
                throw new RuntimeException($this->extractSqlServerMessage($e->getMessage()), 0, $e);
            }
        }

        // Chế độ SQLite tương thích: mô phỏng Transaction + đồng bộ post_count + audit_logs
        return DB::transaction(function () use ($postId, $newCategoryId, $actorUserId, $note) {
            $post = Post::where('id', $postId)->lockForUpdate()->first();
            if (! $post) {
                throw new RuntimeException('Bài viết không tồn tại. Giao tác đã được ROLLBACK.');
            }

            $newCategory = Category::where('id', $newCategoryId)->lockForUpdate()->first();
            if (! $newCategory) {
                throw new RuntimeException('Chuyên mục đích không tồn tại. Giao tác đã được ROLLBACK.');
            }

            if ($post->category_id !== null && (int) $post->category_id === (int) $newCategory->id) {
                throw new RuntimeException('Bài viết đã thuộc chuyên mục này rồi. Giao tác đã được ROLLBACK.');
            }

            $oldCategoryId = $post->category_id ? (int) $post->category_id : null;
            $oldCategory = $oldCategoryId ? Category::where('id', $oldCategoryId)->lockForUpdate()->first() : null;
            $oldCategoryName = $oldCategory?->name ?? 'Chưa phân loại';

            $post->category_id = $newCategory->id;
            $post->save();

            // Mô phỏng trigger trg_posts_sync_category_count trên SQLite
            $oldCount = $oldCategoryId ? $this->recalculateCategoryPostCount($oldCategoryId) : 0;
            $newCount = $this->recalculateCategoryPostCount((int) $newCategory->id);

            $description = "Chuyển bài #{$post->id} từ \"{$oldCategoryName}\" sang \"{$newCategory->name}\""
                .($note !== null ? " | Ghi chú: {$note}" : '');

            AuditLog::create([
                'user_id' => $actorUserId,
                'action' => 'TRANSFER_POST_CATEGORY',
                'target_table' => 'posts',
                'target_id' => $post->id,
                'old_value' => json_encode([
                    'category_id' => $oldCategoryId,
                    'category_name' => $oldCategoryName,
                ], JSON_UNESCAPED_UNICODE),
                'new_value' => json_encode([
                    'category_id' => (int) $newCategory->id,
                    'category_name' => $newCategory->name,
                ], JSON_UNESCAPED_UNICODE),
                'description' => $description,
                'created_at' => now(),
            ]);

            return [
                'post_id' => (int) $post->id,
                'old_category_name' => $oldCategoryName,
                'old_category_post_count' => $oldCount,
                'new_category_name' => $newCategory->name,
                'new_category_post_count' => $newCount,
                'message' => $description,
            ];
        });
    }

    /**
     * Đồng bộ lại categories.post_count khi KHÔNG chạy SQL Server
     * (trên SQL Server việc này do trigger trg_posts_sync_category_count đảm nhận).
     */
    public function syncCategoryPostCountsOnFallback(array $categoryIds): void
    {
        if ($this->isSqlServer()) {
            return;
        }

        foreach (array_unique(array_filter($categoryIds)) as $categoryId) {
            $this->recalculateCategoryPostCount((int) $categoryId);
        }
    }

    private function recalculateCategoryPostCount(int $categoryId): int
    {
        $count = Post::where('category_id', $categoryId)->count();
        Category::where('id', $categoryId)->update(['post_count' => $count]);

        return $count;
    }

    private function extractSqlServerMessage(string $raw): string
    {
        if (preg_match('/\[SQL Server\](.+?)(\(Connection:|$)/su', $raw, $m)) {
            return trim($m[1]);
        }

        return $raw;
    }
}
