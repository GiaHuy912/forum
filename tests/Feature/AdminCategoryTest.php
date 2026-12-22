<?php

namespace Tests\Feature;

use App\Models\Category;
use App\Models\User;
use Illuminate\Foundation\Testing\LazilyRefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class AdminCategoryTest extends TestCase
{
    use LazilyRefreshDatabase;

    public function test_only_admins_can_view_and_change_categories(): void
    {
        $this->get('/admin/categories')->assertRedirect('/login');
        $category = Category::create(['name' => 'Học tập']);
        $this->actingAs(User::factory()->create());
        $this->get('/admin/categories')->assertForbidden();
        $this->post('/admin/categories', ['name' => 'Mới'])->assertForbidden();
        $this->delete("/admin/categories/{$category->id}")->assertForbidden();
        $this->post("/admin/categories/{$category->id}/merge", ['target_id' => 2])->assertForbidden();
        $this->assertDatabaseCount('categories', 1);
        $this->assertDatabaseMissing('audit_logs', ['target_table' => 'categories']);
    }

    public function test_create_validates_input_trims_names_and_rejects_duplicates(): void
    {
        $this->asAdmin();
        $this->from('/admin/categories')->post('/admin/categories', [
            'name' => '   ', 'description' => str_repeat('a', 501),
        ])->assertSessionHasErrors(['name', 'description']);
        $this->post('/admin/categories', ['name' => str_repeat('a', 151)])->assertSessionHasErrors('name');
        $this->post('/admin/categories', ['name' => '  Đồ án  ', 'description' => '  Lịch nộp  '])
            ->assertRedirect('/admin/categories')->assertSessionHas('success');
        $this->post('/admin/categories', ['name' => ' ĐỒ ÁN '])->assertSessionHas('error', 'Tên chuyên mục đã tồn tại.');
        $this->assertDatabaseCount('categories', 1);
        $this->assertDatabaseHas('categories', ['name' => 'Đồ án', 'description' => 'Lịch nộp', 'post_count' => 0]);
    }

    public function test_statistics_include_replies_empty_categories_locked_posts_and_latest_id_for_tied_dates(): void
    {
        $admin = $this->asAdmin();
        $study = Category::create(['name' => 'Học tập']);
        Category::create(['name' => 'Rỗng']);
        $first = $this->postIn($study, $admin);
        $last = $this->postIn($study, $admin, 'locked');
        $comment = ['post_id' => $first, 'user_id' => $admin->id, 'content' => 'Nội dung'];
        $parent = DB::table('comments')->insertGetId($comment);
        DB::table('comments')->insert($comment + ['parent_id' => $parent]);
        DB::table('comments')->insert($comment);

        $response = $this->get('/admin/categories')->assertOk()->assertSee('1,50')->assertSee('LỆCH');
        [$active, $empty] = $response->viewData('categories')->all();
        $this->assertEquals([2, 3, 1, $last], [$active->total_posts, $active->total_comments, $active->locked_posts, $active->latest_post_id]);
        $this->assertEquals([0, 0, 0, null], [$empty->total_posts, $empty->total_comments, $empty->comment_rate, $empty->latest_post_id]);
    }

    public function test_delete_checks_real_posts_even_if_counter_is_zero_and_logs_only_success(): void
    {
        $admin = $this->asAdmin();
        $study = Category::create(['name' => 'Học tập']);
        $empty = Category::create(['name' => 'Rỗng']);
        $post = $this->postIn($study, $admin);
        $this->delete("/admin/categories/{$study->id}")->assertSessionHas('error');
        $this->assertDatabaseHas('posts', ['id' => $post, 'category_id' => $study->id]);
        $this->assertModelExists($study);
        $this->assertDatabaseMissing('audit_logs', ['target_table' => 'categories']);
        $this->delete("/admin/categories/{$empty->id}", ['user_id' => 999])->assertSessionHas('success');
        $this->assertModelMissing($empty);
        $this->assertDatabaseHas('audit_logs', [
            'user_id' => $admin->id, 'action' => 'DELETE_CATEGORY', 'target_id' => $empty->id,
        ]);
        $this->get('/admin/categories')->assertOk()->assertSee('Rỗng · Chuyên mục rỗng');
    }

    public function test_merge_preserves_post_ids_comments_status_counts_and_actor(): void
    {
        $admin = $this->asAdmin();
        $from = Category::create(['name' => 'Nguồn']);
        $to = Category::create(['name' => 'Đích']);
        $post = $this->postIn($from, $admin, 'locked');
        $this->postIn($from, $admin);
        $this->postIn($to, $admin);
        DB::table('comments')->insert(['post_id' => $post, 'user_id' => $admin->id, 'content' => 'Giữ lại']);
        $url = "/admin/categories/{$from->id}/merge";
        $this->post($url, ['target_id' => $from->id])->assertSessionHas('error');
        $this->post($url, ['target_id' => 999])->assertSessionHas('error');
        $this->post($url, ['target_id' => 0])->assertSessionHasErrors('target_id');
        $this->assertDatabaseMissing('audit_logs', ['target_table' => 'categories']);
        $this->post($url, ['target_id' => $to->id])->assertSessionHas('success');
        $this->assertModelMissing($from);
        $this->assertSame(3, $to->refresh()->post_count);
        $this->assertDatabaseHas('posts', ['id' => $post, 'category_id' => $to->id, 'status' => 'locked']);
        $this->assertDatabaseHas('comments', ['post_id' => $post, 'content' => 'Giữ lại']);
        $this->assertDatabaseHas('audit_logs', ['user_id' => $admin->id, 'action' => 'MERGE_CATEGORIES', 'target_id' => $from->id]);
        $this->get('/admin/categories')->assertOk()->assertSee('Nguồn → Đích · 2 bài')->assertSee('1/1 khớp');
    }

    public function test_failed_audit_rolls_back_delete_and_merge(): void
    {
        $admin = $this->asAdmin();
        $from = Category::create(['name' => 'Nguồn']);
        $to = Category::create(['name' => 'Đích']);
        $post = $this->postIn($from, $admin);
        DB::statement("CREATE TRIGGER fail_log BEFORE INSERT ON audit_logs BEGIN SELECT RAISE(ABORT, 'Log failed'); END");
        $this->delete("/admin/categories/{$to->id}")->assertSessionHas('error');
        $this->assertModelExists($to);
        $this->post("/admin/categories/{$from->id}/merge", ['target_id' => $to->id])->assertSessionHas('error');
        $this->assertModelExists($from);
        $this->assertDatabaseHas('posts', ['id' => $post, 'category_id' => $from->id]);
        $this->assertSame(0, $to->refresh()->post_count);
        $this->assertDatabaseMissing('audit_logs', ['target_table' => 'categories']);
    }

    private function asAdmin(): User
    {
        $admin = User::factory()->create(['role' => 'admin']);
        $this->actingAs($admin);

        return $admin;
    }

    private function postIn(Category $category, User $author, string $status = 'active'): int
    {
        return DB::table('posts')->insertGetId([
            'category_id' => $category->id, 'user_id' => $author->id, 'title' => 'Bài viết',
            'status' => $status, 'content' => 'Nội dung bài', 'created_at' => '2026-12-15 10:30:00',
        ]);
    }
}
