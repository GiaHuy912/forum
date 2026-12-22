<?php

namespace Tests\Feature;

use App\Models\AuditLog;
use App\Models\Comment;
use App\Models\Post;
use App\Models\User;
use App\Services\CommentDatabaseService;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Database\QueryException;
use Illuminate\Foundation\Testing\LazilyRefreshDatabase;
use Illuminate\Support\Facades\DB;
use PHPUnit\Framework\Attributes\TestWith;
use Tests\TestCase;

class CommentControllerTest extends TestCase
{
    use LazilyRefreshDatabase;

    public function test_authenticated_user_can_reply_to_an_admin_reply(): void
    {
        $admin = User::factory()->create(['role' => 'admin']);
        $user = User::factory()->create();

        $post = Post::create([
            'user_id' => $admin->id,
            'title' => 'Bài viết kiểm thử',
            'content' => 'Nội dung bài viết kiểm thử.',
        ]);

        $adminComment = Comment::create([
            'post_id' => $post->id,
            'user_id' => $admin->id,
            'content' => 'Bình luận của admin',
        ]);

        $adminReply = Comment::create([
            'post_id' => $post->id,
            'user_id' => $admin->id,
            'parent_id' => $adminComment->id,
            'content' => 'Phản hồi của admin',
        ]);

        $this->actingAs($user)
            ->get(route('posts.show', $post))
            ->assertOk()
            ->assertSee('reply-form-'.$adminReply->id);

        $this->actingAs($user)
            ->post(route('comments.store', $post), [
                'parent_id' => $adminReply->id,
                'content' => 'Phản hồi lồng bên trong',
            ])
            ->assertRedirect(route('posts.show', $post));

        $this->assertDatabaseHas('comments', [
            'post_id' => $post->id,
            'user_id' => $user->id,
            'parent_id' => $adminReply->id,
            'content' => 'Phản hồi lồng bên trong',
        ]);

        $this->assertDatabaseHas('posts', ['id' => $post->id, 'comment_count' => 3]);
        $this->get(route('posts.show', $post))
            ->assertOk()
            ->assertSeeText('Bình luận (3)')
            ->assertSeeText('Phản hồi lồng bên trong');
    }

    public function test_guests_can_read_comments_but_must_login_to_comment(): void
    {
        $owner = User::factory()->create();
        $post = $this->createPost($owner);
        $post->comments()->create(['user_id' => $owner->id, 'content' => 'Một bình luận công khai']);

        $this->get(route('posts.show', $post))->assertOk()->assertSeeText('Một bình luận công khai');
        $this->post(route('comments.store', $post), ['content' => 'Thử đăng khi chưa đăng nhập'])
            ->assertRedirect(route('login'));

        $this->assertDatabaseCount('comments', 1);
    }

    public function test_comment_uses_the_signed_in_author_and_displays_escaped_content(): void
    {
        $admin = User::factory()->create(['role' => 'admin']);
        $member = User::factory()->create();
        $post = $this->createPost($admin);
        $text = 'Ví dụ thẻ <em>SQL</em>';

        $this->actingAs($member)->post(route('comments.store', $post), [
            'content' => $text, 'user_id' => $admin->id, 'post_id' => -1,
        ])->assertRedirect(route('posts.show', $post));

        $this->assertDatabaseHas('comments', ['post_id' => $post->id, 'user_id' => $member->id, 'content' => $text]);
        $this->actingAs($admin)->get(route('posts.show', $post))->assertOk()
            ->assertSeeText('comment_count: 1 · Thực tế: 1')->assertSee($text)->assertDontSee($text, false);
    }

    #[TestWith(['locked'])]
    #[TestWith(['hidden'])]
    public function test_closed_post_rejects_new_comments_replies_and_edits(string $status): void
    {
        $user = User::factory()->create();
        $post = $this->createPost($user);
        $root = $post->comments()->create(['user_id' => $user->id, 'content' => 'Bình luận ban đầu']);
        $post->update(['status' => $status]);
        $this->actingAs($user);

        $this->get(route('posts.show', $post))->assertOk()
            ->assertSeeText('Bình luận ban đầu')->assertDontSeeText('Đăng bình luận')
            ->assertDontSee('reply-form-'.$root->id)->assertDontSee('edit-form-'.$root->id);
        $this->get(route('comments.edit', $root))->assertForbidden();
        $this->post(route('comments.store', $post), ['content' => 'Bình luận mới'])
            ->assertSessionHasErrors('content');
        $this->post(route('comments.store', $post), ['content' => 'Trả lời mới', 'parent_id' => $root->id])
            ->assertSessionHasErrors('content');
        $this->put(route('comments.update', $root), ['content' => 'Sửa khi đã khóa'])
            ->assertSessionHasErrors('content');

        $this->assertDatabaseCount('comments', 1);
        $this->assertDatabaseHas('comments', ['id' => $root->id, 'content' => 'Bình luận ban đầu']);
        $this->assertDatabaseHas('posts', ['id' => $post->id, 'comment_count' => 1]);
        $this->assertDatabaseCount('audit_logs', 1);
        $this->assertDatabaseHas('audit_logs', ['action' => 'CREATE_COMMENT', 'target_id' => $root->id]);
    }

    public function test_reply_requires_a_parent_on_the_same_post(): void
    {
        $user = User::factory()->create();
        $post = $this->createPost($user);
        $elsewhere = $this->createPost($user);
        $parent = $elsewhere->comments()->create(['user_id' => $user->id, 'content' => 'Ở bài khác']);

        $this->actingAs($user)->post(route('comments.store', $post), [
            'content' => 'Trả lời nhầm', 'parent_id' => $parent->id,
        ])->assertSessionHasErrors('parent_id');

        $this->assertDatabaseCount('comments', 1);
        $this->assertDatabaseHas('posts', ['id' => $post->id, 'comment_count' => 0]);
    }

    public function test_spam_filter_only_blocks_a_recent_duplicate_by_the_same_author_in_the_same_thread(): void
    {
        $this->freezeTime();
        $user = User::factory()->create();
        $other = User::factory()->create();
        $post = $this->createPost($user);
        $url = route('comments.store', $post);
        $payload = ['content' => 'Đồng ý với bạn!'];
        $root = $post->comments()->create($payload + ['user_id' => $user->id]);

        $this->actingAs($user)->post($url, $payload)->assertSessionHasErrors([
            'content' => 'Bạn vừa gửi nội dung này. Vui lòng đợi 30 giây trước khi gửi lại.',
        ]);
        $this->assertDatabaseHas('posts', ['id' => $post->id, 'comment_count' => 1]);
        $this->post($url, $payload + ['parent_id' => $root->id])->assertSessionHasNoErrors();
        $this->actingAs($other)->post($url, $payload)->assertSessionHasNoErrors();
        $this->travel(29)->seconds();
        $this->actingAs($user)->post($url, $payload)->assertSessionHasErrors([
            'content' => 'Bạn vừa gửi nội dung này. Vui lòng đợi 1 giây trước khi gửi lại.',
        ]);
        $this->travel(1)->second();
        $this->post($url, $payload)->assertSessionHasNoErrors();

        $this->assertDatabaseCount('comments', 4);
        $this->assertDatabaseHas('posts', ['id' => $post->id, 'comment_count' => 4]);
    }

    public function test_rolling_limit_includes_replies_across_posts_but_not_edits_or_rejected_attempts(): void
    {
        $this->freezeTime();
        $user = User::factory()->create();
        $other = User::factory()->create();
        $first = $this->createPost($user);
        $second = $this->createPost($other);
        $url = route('comments.store', $first);
        $this->actingAs($user)->post($url, ['content' => 'Thứ nhất'])->assertSessionHasNoErrors();
        $root = $first->comments()->sole();
        $this->travel(10)->seconds();
        $this->put(route('comments.update', $root), ['content' => 'Đã sửa'])->assertSessionHasNoErrors();
        $this->post($url, ['parent_id' => $root->id, 'content' => 'Thứ hai'])->assertSessionHasNoErrors();
        foreach (['Thứ ba', 'Thứ tư', 'Thứ năm'] as $content) {
            $this->post(route('comments.store', $second), ['content' => $content])->assertSessionHasNoErrors();
        }

        $draft = ['parent_id' => $root->id, 'content' => 'Thứ sáu'];
        $page = route('posts.show', $first);
        $this->from($page)->post($url, $draft)->assertRedirect($page);
        $this->get($page)->assertOk()
            ->assertSeeText('Giới hạn 5 bình luận trong 60 giây. Vui lòng đợi 50 giây trước khi gửi lại.')
            ->assertSee('Thứ sáu')->assertSeeText('Tối đa 5 bình luận trong 60 giây');
        $this->assertDatabaseHas('posts', ['id' => $first->id, 'comment_count' => 2]);
        $this->assertDatabaseHas('posts', ['id' => $second->id, 'comment_count' => 3]);
        $this->assertSame(5, AuditLog::where('action', 'CREATE_COMMENT')->count());
        $this->actingAs($other)->post($url, $draft)->assertSessionHasNoErrors();

        $this->travel(49)->seconds();
        $this->actingAs($user)->post($url, $draft)->assertSessionHasErrors([
            'content' => 'Giới hạn 5 bình luận trong 60 giây. Vui lòng đợi 1 giây trước khi gửi lại.',
        ]);
        $this->travel(1)->second();
        $this->post($url, $draft)->assertSessionHasNoErrors();
        $this->post($url, ['content' => 'Thứ bảy'])->assertSessionHasErrors([
            'content' => 'Giới hạn 5 bình luận trong 60 giây. Vui lòng đợi 10 giây trước khi gửi lại.',
        ]);
        $this->assertDatabaseCount('comments', 7);
        $this->assertDatabaseHas('posts', ['id' => $first->id, 'comment_count' => 4]);
    }

    public function test_deleting_does_not_refund_submissions_and_the_longer_wait_wins(): void
    {
        $this->freezeTime();
        $user = User::factory()->create();
        $post = $this->createPost($user);
        $url = route('comments.store', $post);
        $this->actingAs($user);
        foreach (range(1, 4) as $number) {
            $this->post($url, ['content' => "Bình luận $number"])->assertSessionHasNoErrors();
        }
        $this->delete(route('comments.destroy', $post->comments()->firstOrFail()))->assertSessionHasNoErrors();
        $this->travel(45)->seconds();
        $payload = ['content' => 'Bình luận thứ năm'];
        $this->post($url, $payload)->assertSessionHasNoErrors();
        $this->post($url, $payload)->assertSessionHasErrors([
            'content' => 'Bạn vừa gửi nội dung này. Vui lòng đợi 30 giây trước khi gửi lại.',
        ]);
        $this->post($url, ['content' => 'Nội dung khác'])->assertSessionHasErrors([
            'content' => 'Giới hạn 5 bình luận trong 60 giây. Vui lòng đợi 15 giây trước khi gửi lại.',
        ]);
        $this->assertDatabaseHas('posts', ['id' => $post->id, 'comment_count' => 4]);
        $this->assertSame(5, AuditLog::where('action', 'CREATE_COMMENT')->count());
    }

    public function test_edit_logs_old_and_new_content_only_when_changed(): void
    {
        $author = User::factory()->create();
        $editor = User::factory()->create(['role' => 'admin']);
        $post = $this->createPost($author);
        $comment = $post->comments()->create(['user_id' => $author->id, 'content' => 'Bản cũ']);
        $payload = ['content' => 'Bản mới: "SQL"'];

        $this->actingAs($editor)->put(route('comments.update', $comment), $payload)
            ->assertRedirect(route('posts.show', $post));
        $this->put(route('comments.update', $comment), $payload)->assertSessionHasNoErrors();

        $this->assertDatabaseCount('audit_logs', 2);
        $log = AuditLog::where('action', 'UPDATE_COMMENT')->sole();
        $this->assertSame($editor->id, $log->user_id);
        $this->assertSame($comment->id, $log->target_id);
        $this->assertSame('Bản cũ', json_decode($log->old_value, true)['content']);
        $this->assertSame($payload['content'], json_decode($log->new_value, true)['content']);
        $this->assertDatabaseHas('posts', ['id' => $post->id, 'comment_count' => 1]);
    }

    public function test_deleting_a_branch_keeps_its_parent_and_sibling_and_logs_the_exact_count(): void
    {
        $owner = User::factory()->create();
        $other = User::factory()->create();
        $post = $this->createPost($owner);
        $root = $post->comments()->create(['user_id' => $other->id, 'content' => 'Gốc']);
        $branch = $root->replies()->create(['post_id' => $post->id, 'user_id' => $owner->id, 'content' => 'Xóa nhánh']);
        $sibling = $root->replies()->create(['post_id' => $post->id, 'user_id' => $other->id, 'content' => 'Giữ lại']);
        $child = $branch->replies()->create(['post_id' => $post->id, 'user_id' => $other->id, 'content' => 'Con']);
        $child->replies()->create(['post_id' => $post->id, 'user_id' => $owner->id, 'content' => 'Cháu']);

        $this->actingAs($owner)->delete(route('comments.destroy', $branch))
            ->assertRedirect(route('posts.show', $post));

        $this->assertDatabaseCount('comments', 2);
        $this->assertModelExists($root);
        $this->assertModelExists($sibling);
        $this->assertDatabaseHas('posts', ['id' => $post->id, 'comment_count' => 2]);
        $this->assertDatabaseCount('audit_logs', 6);
        $log = AuditLog::where('action', 'DELETE_COMMENT_TREE')->sole();
        $this->assertSame($branch->id, $log->target_id);
        $this->assertSame($owner->id, $log->user_id);
        $this->assertSame(3, json_decode($log->old_value, true)['deleted_count']);
    }

    public function test_audit_failure_rolls_back_the_entire_comment_tree_and_counter(): void
    {
        $owner = User::factory()->create();
        $post = $this->createPost($owner);
        $root = $post->comments()->create(['user_id' => $owner->id, 'content' => 'Gốc']);
        $child = $post->comments()->create(['user_id' => $owner->id, 'parent_id' => $root->id, 'content' => 'Con']);
        $grandchild = $post->comments()->create(['user_id' => $owner->id, 'parent_id' => $child->id, 'content' => 'Cháu']);
        $before = DB::table('audit_logs')->orderBy('id')->get()->toJson();

        DB::unprepared(<<<'SQL'
            CREATE TEMP TRIGGER fail_comment_deletion_audit AFTER INSERT ON audit_logs
            WHEN NEW.action = 'DELETE_COMMENT_TREE' AND json_extract(NEW.old_value, '$.deleted_count') = 3
                AND NOT EXISTS (SELECT 1 FROM comments WHERE post_id = json_extract(NEW.old_value, '$.post_id'))
                AND (SELECT comment_count FROM posts WHERE id = json_extract(NEW.old_value, '$.post_id')) = 0
            BEGIN
                SELECT RAISE(ABORT, 'TEST_DELETE_AUDIT_FAILED');
            END;
            SQL);
        try {
            $this->withoutExceptionHandling()->actingAs($owner)->delete(route('comments.destroy', $root));
            $this->fail('The audit write should fail after the branch has been removed.');
        } catch (QueryException $exception) {
            $this->assertStringContainsString('TEST_DELETE_AUDIT_FAILED', $exception->errorInfo[2]);
        } finally {
            DB::statement('DROP TRIGGER IF EXISTS temp.fail_comment_deletion_audit');
        }

        $this->assertDatabaseCount('comments', 3);
        $this->assertDatabaseHas('comments', ['id' => $root->id, 'parent_id' => null]);
        $this->assertDatabaseHas('comments', ['id' => $child->id, 'parent_id' => $root->id]);
        $this->assertDatabaseHas('comments', ['id' => $grandchild->id, 'parent_id' => $child->id]);
        $this->assertDatabaseHas('posts', ['id' => $post->id, 'comment_count' => 3]);
        $this->assertSame($before, DB::table('audit_logs')->orderBy('id')->get()->toJson());
    }

    public function test_a_stale_delete_or_reply_cannot_create_a_second_log_or_an_orphan(): void
    {
        $owner = User::factory()->create();
        $post = $this->createPost($owner);
        $root = $post->comments()->create(['user_id' => $owner->id, 'content' => 'Nhánh đã xóa']);
        $this->actingAs($owner)->delete(route('comments.destroy', $root))->assertSessionHasNoErrors();
        $this->post(route('comments.store', $post), ['parent_id' => $root->id, 'content' => 'Phản hồi muộn'])
            ->assertSessionHasErrors('parent_id');

        try {
            $this->app->make(CommentDatabaseService::class)->deleteTree($root, $owner->id);
            $this->fail('A model loaded before the first deletion must not be deleted twice.');
        } catch (ModelNotFoundException $exception) {
            $this->assertSame(Comment::class, $exception->getModel());
        }

        $this->assertDatabaseCount('comments', 0);
        $this->assertDatabaseHas('posts', ['id' => $post->id, 'comment_count' => 0]);
        $this->assertSame(1, AuditLog::where('action', 'DELETE_COMMENT_TREE')->count());
    }

    public function test_other_member_cannot_edit_or_delete_someone_elses_branch(): void
    {
        $owner = User::factory()->create();
        $post = $this->createPost($owner);
        $comment = $post->comments()->create(['user_id' => $owner->id, 'content' => 'Bản gốc']);

        $this->actingAs(User::factory()->create())
            ->put(route('comments.update', $comment), ['content' => 'Bản khác'])->assertForbidden();
        $this->delete(route('comments.destroy', $comment))->assertForbidden();

        $this->assertDatabaseHas('comments', ['id' => $comment->id, 'content' => 'Bản gốc']);
        $this->assertDatabaseCount('audit_logs', 1);
        $this->assertDatabaseHas('audit_logs', ['action' => 'CREATE_COMMENT', 'target_id' => $comment->id]);
    }

    public function test_moving_and_deleting_the_last_comment_resets_both_counts(): void
    {
        $owner = User::factory()->create();
        $from = $this->createPost($owner);
        $to = $this->createPost($owner);
        $comment = $from->comments()->create(['user_id' => $owner->id, 'content' => 'Di chuyển']);

        $comment->update(['post_id' => $to->id]);
        $this->assertDatabaseHas('posts', ['id' => $from->id, 'comment_count' => 0]);
        $this->assertDatabaseHas('posts', ['id' => $to->id, 'comment_count' => 1]);

        $this->actingAs($owner)->delete(route('comments.destroy', $comment))
            ->assertRedirect(route('posts.show', $to))->assertSessionHas('success', 'Đã xóa bình luận.');
        $this->assertDatabaseHas('posts', ['id' => $to->id, 'comment_count' => 0]);
    }

    private function createPost(User $user): Post
    {
        return $user->posts()->create(['title' => 'Hệ quản trị CSDL', 'content' => 'Thảo luận về SQL Server.']);
    }
}
