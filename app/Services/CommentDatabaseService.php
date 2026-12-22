<?php

namespace App\Services;

use App\Models\AuditLog;
use App\Models\Comment;
use App\Models\Post;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Database\QueryException;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class CommentDatabaseService
{
    private const CLOSED = 'Bài viết đã khóa hoặc bị ẩn, không thể bình luận.';

    private const DUPLICATE_SECONDS = 30;

    private const WINDOW_SECONDS = 60;

    private const MAX_SUBMISSIONS = 5;

    private const INVALID_PARENT = 'Bình luận cha không tồn tại hoặc thuộc bài viết khác.';

    /** @return array{commentsByParent: Collection, actualCount: int} */
    public function thread(Post $post): array
    {
        if (DB::getDriverName() === 'sqlsrv') {
            $comments = Comment::query()->from('dbo.vw_comment_details')
                ->select('comment_id as id', 'post_id', 'user_id', 'author_name', 'content', 'parent_id', 'created_at')
                ->where('post_id', $post->id)->oldest()->orderBy('comment_id')->get();
            $actualCount = (int) DB::scalar('SELECT dbo.fn_count_post_comments(?)', [$post->id]);
        } else {
            $comments = $post->comments()->with('user:id,name')->oldest()->orderBy('id')->get();
            $actualCount = $comments->count();
        }

        return ['commentsByParent' => $comments->groupBy('parent_id'), 'actualCount' => $actualCount];
    }

    public function add(Post $post, int $userId, string $content, ?int $parentId): void
    {
        if (DB::getDriverName() === 'sqlsrv') {
            try {
                $result = DB::selectOne(<<<'SQL'
                    BEGIN TRY
                        EXEC dbo.sp_add_comment @post_id = ?, @user_id = ?, @content = ?, @parent_id = ?;
                        SELECT 0 AS error_code, 0 AS wait_seconds;
                    END TRY
                    BEGIN CATCH
                        IF ERROR_NUMBER() NOT IN (51307, 51309) THROW;
                        SELECT ERROR_NUMBER() AS error_code, ERROR_STATE() AS wait_seconds;
                    END CATCH;
                    SQL, [$post->id, $userId, $content, $parentId], false);
                if ((int) $result->error_code !== 0) {
                    $this->rejectSubmission((int) $result->error_code === 51309, (int) $result->wait_seconds);
                }
            } catch (QueryException $e) {
                $this->throwValidationError($e);
            }

            return;
        }

        DB::transaction(function () use ($post, $userId, $content, $parentId) {
            $this->requireOpenPost($post->id);
            if ($parentId !== null && ! $post->comments()->whereKey($parentId)->exists()) {
                throw ValidationException::withMessages(['parent_id' => self::INVALID_PARENT]);
            }

            $this->checkSubmissionWindow($post, $userId, $content, $parentId);
            $post->comments()->create(['user_id' => $userId, 'parent_id' => $parentId, 'content' => $content]);
        }, attempts: 3);
    }

    private function checkSubmissionWindow(Post $post, int $userId, string $content, ?int $parentId): void
    {
        $now = now()->startOfSecond();
        $duplicate = $post->comments()->where('user_id', $userId)->where('parent_id', $parentId)
            ->where('content', $content)->where('created_at', '>', $now->copy()->subSeconds(self::DUPLICATE_SECONDS))
            ->where('created_at', '<=', $now)->latest()->first(['created_at']);
        $fifth = AuditLog::query()->where('user_id', $userId)->where('action', 'CREATE_COMMENT')
            ->where('created_at', '>', $now->copy()->subSeconds(self::WINDOW_SECONDS))
            ->where('created_at', '<=', $now)->latest()->skip(self::MAX_SUBMISSIONS - 1)->first(['created_at']);

        $duplicateWait = $duplicate ? $duplicate->created_at->timestamp + self::DUPLICATE_SECONDS - $now->timestamp : 0;
        $quotaWait = $fifth ? $fifth->created_at->timestamp + self::WINDOW_SECONDS - $now->timestamp : 0;
        if ($quotaWait > 0 || $duplicateWait > 0) {
            $this->rejectSubmission($quotaWait >= $duplicateWait, max($quotaWait, $duplicateWait));
        }
    }

    private function rejectSubmission(bool $quotaReached, int $seconds): never
    {
        $reason = $quotaReached
            ? sprintf('Giới hạn %d bình luận trong %d giây.', self::MAX_SUBMISSIONS, self::WINDOW_SECONDS)
            : 'Bạn vừa gửi nội dung này.';

        throw ValidationException::withMessages([
            'content' => "{$reason} Vui lòng đợi {$seconds} giây trước khi gửi lại.",
        ]);
    }

    public function update(Comment $comment, int $actorId, string $content): void
    {
        if (DB::getDriverName() === 'sqlsrv') {
            DB::statement("DECLARE @actor INT = ?; EXEC sys.sp_set_session_context @key=N'actor_user_id', @value=@actor", [$actorId]);
            try {
                $comment->update(['content' => $content]);
            } catch (QueryException $e) {
                $this->throwValidationError($e);
            } finally {
                DB::statement("EXEC sys.sp_set_session_context @key=N'actor_user_id', @value=NULL");
            }

            return;
        }

        DB::transaction(function () use ($comment, $actorId, $content) {
            $this->requireOpenPost($comment->post_id);
            $current = Comment::lockForUpdate()->findOrFail($comment->id);
            if ($current->content === $content) {
                return;
            }

            $old = $current->content;
            $current->update(['content' => $content]);
            AuditLog::create([
                'user_id' => $actorId,
                'action' => 'UPDATE_COMMENT',
                'target_table' => 'comments',
                'target_id' => $current->id,
                'old_value' => json_encode(['author_id' => $current->user_id, 'content' => $old], JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE),
                'new_value' => json_encode(['author_id' => $current->user_id, 'content' => $content], JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE),
                'description' => "Sửa bình luận trong bài #{$current->post_id}",
            ]);
        });
    }

    public function deleteTree(Comment $comment, int $actorId): int
    {
        if (DB::getDriverName() === 'sqlsrv') {
            try {
                return (int) DB::scalar(<<<'SQL'
                    DECLARE @removed INT;
                    EXEC dbo.sp_tx_delete_comment_tree @comment_id = ?, @actor_user_id = ?, @deleted_count = @removed OUTPUT;
                    SELECT @removed AS deleted_count;
                    SQL, [$comment->id, $actorId], false);
            } catch (QueryException $e) {
                if ((int) ($e->errorInfo[1] ?? 0) === 51308) {
                    throw (new ModelNotFoundException)->setModel(Comment::class, [$comment->id]);
                }

                $this->throwValidationError($e);
            }
        }

        return DB::transaction(function () use ($comment, $actorId) {
            $post = Post::lockForUpdate()->findOrFail($comment->post_id);
            $root = $post->comments()->lockForUpdate()->findOrFail($comment->id);
            $before = $post->comments()->count();
            // SQLite cascades the entire branch; DELETE itself only reports the root row.
            $root->delete();
            $removed = $before - $post->comments()->count();
            AuditLog::create([
                'user_id' => $actorId,
                'action' => 'DELETE_COMMENT_TREE',
                'target_table' => 'comments',
                'target_id' => $comment->id,
                'old_value' => json_encode(['post_id' => $post->id, 'deleted_count' => $removed], JSON_THROW_ON_ERROR),
                'description' => "Xóa nhánh gồm {$removed} bình luận trong bài #{$post->id}",
            ]);

            return $removed;
        });
    }

    private function requireOpenPost(int $postId): void
    {
        if (Post::lockForUpdate()->findOrFail($postId)->status !== 'active') {
            throw ValidationException::withMessages(['content' => self::CLOSED]);
        }
    }

    private function throwValidationError(QueryException $e): never
    {
        $errors = match ((int) ($e->errorInfo[1] ?? 0)) {
            51301 => ['content' => 'Bài viết không tồn tại.'],
            51302 => ['content' => self::CLOSED],
            51303 => ['content' => 'Tài khoản không tồn tại hoặc đã bị vô hiệu hóa.'],
            51304 => ['parent_id' => self::INVALID_PARENT],
            51305, 2628, 8152 => ['content' => 'Bình luận phải có từ 2 đến 2000 ký tự.'],
            default => throw $e,
        };

        throw ValidationException::withMessages($errors);
    }
}
