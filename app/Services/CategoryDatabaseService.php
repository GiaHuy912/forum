<?php

namespace App\Services;

use App\Models\AuditLog;
use App\Models\Category;
use App\Models\Post;
use DomainException;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

class CategoryDatabaseService
{
    public function __construct(private PostDatabaseService $posts) {}

    /** @return Collection<int, object> */
    public function statistics(): Collection
    {
        if ($this->posts->isSqlServer()) {
            return collect(DB::select('
                SELECT s.*, c.description, c.post_count AS stored_count, c.updated_at,
                       dbo.fn_count_posts_in_category(c.id) AS actual_count,
                       dbo.fn_get_category_comment_rate(c.id) AS comment_rate
                FROM dbo.vw_category_statistics s
                JOIN dbo.categories c ON c.id = s.category_id
                ORDER BY c.id
            '));
        }

        // Gom bình luận theo bài trước khi đếm để một bài chỉ đóng góp một lần.
        return collect(DB::select("
            WITH per_post AS (
                SELECT p.id, p.title, p.category_id, p.created_at, p.status,
                       COALESCE(cm.amount, 0) AS comments_count,
                       ROW_NUMBER() OVER (PARTITION BY p.category_id ORDER BY p.created_at DESC, p.id DESC) AS rn
                FROM posts p
                LEFT JOIN (SELECT post_id, COUNT(*) AS amount FROM comments GROUP BY post_id) cm ON cm.post_id = p.id
            )
            SELECT c.id AS category_id, c.name AS category_name, c.description, c.updated_at,
                   c.post_count AS stored_count, COUNT(p.id) AS actual_count, COUNT(p.id) AS total_posts,
                   COALESCE(SUM(p.comments_count), 0) AS total_comments,
                   COALESCE(ROUND(AVG(p.comments_count), 2), 0) AS comment_rate,
                   SUM(CASE WHEN p.status = 'locked' THEN 1 ELSE 0 END) AS locked_posts,
                   MAX(CASE WHEN p.rn = 1 THEN p.id END) AS latest_post_id,
                   MAX(CASE WHEN p.rn = 1 THEN p.title END) AS latest_post_title,
                   MAX(CASE WHEN p.rn = 1 THEN p.created_at END) AS latest_post_at
            FROM categories c LEFT JOIN per_post p ON p.category_id = c.id
            GROUP BY c.id, c.name, c.description, c.post_count, c.updated_at
            ORDER BY c.id
        "));
    }

    public function create(string $name, ?string $description): void
    {
        if ($this->posts->isSqlServer()) {
            $this->execute('EXEC dbo.sp_create_category @name = ?, @description = ?', [$name, $description]);

            return;
        }

        DB::transaction(function () use ($name, $description) {
            $names = Category::lockForUpdate()->pluck('name');
            if ($names->contains(fn ($existing) => mb_strtolower(trim($existing)) === mb_strtolower($name))) {
                throw new DomainException('Tên chuyên mục đã tồn tại.');
            }
            Category::create(['name' => $name, 'description' => $description]);
        });
    }

    public function delete(int $id, int $actor): void
    {
        if ($this->posts->isSqlServer()) {
            $this->execute('EXEC dbo.sp_tx_delete_category_safe @category_id = ?, @actor_user_id = ?', [$id, $actor]);

            return;
        }

        DB::transaction(function () use ($id, $actor) {
            $source = Category::lockForUpdate()->find($id);
            if (! $source) {
                throw new DomainException('Chuyên mục cần xóa không tồn tại.');
            }
            if ($source->posts()->lockForUpdate()->first(['id'])) {
                throw new DomainException('Chuyên mục còn bài viết. Hãy chuyển hoặc gộp bài trước khi xóa.');
            }
            $source->delete();
            $this->record($source, $actor);
        });
    }

    public function merge(int $from, int $to, int $actor): void
    {
        if ($from === $to) {
            throw new DomainException('Chuyên mục nguồn và đích phải khác nhau.');
        }
        if ($this->posts->isSqlServer()) {
            $this->execute(
                'EXEC dbo.sp_tx_merge_categories @source_category_id = ?, @target_category_id = ?, @actor_user_id = ?',
                [$from, $to, $actor]
            );

            return;
        }

        DB::transaction(function () use ($from, $to, $actor) {
            $categories = Category::whereIn('id', [$from, $to])->orderBy('id')->lockForUpdate()->get()->keyBy('id');
            if ($categories->count() !== 2) {
                throw new DomainException('Chuyên mục nguồn hoặc đích không tồn tại.');
            }

            $moved = Post::where('category_id', $from)->update(['category_id' => $to]);
            $this->posts->syncCategoryPostCountsOnFallback([$to]);
            $categories[$from]->delete();
            $this->record($categories[$from], $actor, $categories[$to]->refresh(), $moved);
        });
    }

    /** @param list<int|string|null> $bindings */
    private function execute(string $procedure, array $bindings): void
    {
        // Chỉ trả thông báo nghiệp vụ từ file 05. Lỗi hạ tầng vẫn do Laravel xử lý.
        $result = DB::selectFromWriteConnection("
            SET NOCOUNT ON;
            BEGIN TRY
                {$procedure};
                SELECT 0 AS error_code, NULL AS error_message;
            END TRY
            BEGIN CATCH
                IF ERROR_NUMBER() NOT BETWEEN 51201 AND 51207 THROW;
                SELECT ERROR_NUMBER() AS error_code, ERROR_MESSAGE() AS error_message;
            END CATCH
        ", $bindings);

        $row = $result[0] ?? null;
        if (! isset($row->error_code)) {
            throw new DomainException('Không nhận được kết quả từ SQL Server. Hãy kiểm tra lại danh sách.');
        }
        if ((int) $row->error_code !== 0) {
            throw new DomainException("SQL {$row->error_code} · {$row->error_message}");
        }
    }

    private function record(Category $source, int $actor, ?Category $target = null, int $moved = 0): void
    {
        AuditLog::create([
            'action' => $target ? 'MERGE_CATEGORIES' : 'DELETE_CATEGORY',
            'user_id' => $actor,
            'target_table' => 'categories',
            'target_id' => $source->id,
            'old_value' => json_encode(['category_id' => $source->id] + $source->only('name', 'description', 'post_count'), JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE),
            'new_value' => $target ? json_encode([
                'category_id' => $target->id, 'name' => $target->name,
                'post_count' => $target->post_count, 'moved_posts' => $moved,
            ], JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE) : null,
            'description' => $target ? "Đã chuyển {$moved} bài sang chuyên mục #{$target->id} và xóa chuyên mục nguồn." : 'Xóa chuyên mục rỗng',
            'created_at' => now(),
        ]);
    }
}
