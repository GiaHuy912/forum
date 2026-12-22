<?php

namespace Tests\Feature;

use App\Models\AuditLog;
use App\Models\Category;
use App\Models\Post;
use App\Models\Report;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdminModerationTest extends TestCase
{
    use RefreshDatabase;

    private function createAdmin(): User
    {
        $user = User::factory()->create(['reputation' => 100]);
        $user->forceFill(['role' => 'admin'])->save();

        return $user;
    }

    public function test_admin_can_view_statistics_reports_and_audit_logs(): void
    {
        $admin = $this->createAdmin();

        $this->actingAs($admin)->get(route('admin.statistics.index'))->assertOk();
        $this->actingAs($admin)->get(route('admin.reports.index'))->assertOk();
        $this->actingAs($admin)->get(route('admin.audit-logs.index'))->assertOk();
    }

    public function test_toggle_post_lock_updates_status_and_writes_audit_log(): void
    {
        $admin = $this->createAdmin();
        $author = User::factory()->create(['reputation' => 50]);
        $category = Category::create(['name' => 'Học tập', 'description' => 'Test']);
        $post = Post::create([
            'user_id' => $author->id,
            'category_id' => $category->id,
            'title' => 'Bài test khóa',
            'content' => 'Nội dung test',
            'status' => 'active',
        ]);

        $this->actingAs($admin)
            ->post(route('admin.posts.toggle-lock', $post))
            ->assertRedirect();

        $this->assertSame('locked', $post->fresh()->status);
        $this->assertDatabaseHas('audit_logs', [
            'action' => 'LOCK_POST',
            'target_table' => 'posts',
            'target_id' => $post->id,
        ]);
    }

    public function test_resolve_report_invalid_id_rolls_back_cleanly(): void
    {
        $admin = $this->createAdmin();
        $logsBefore = AuditLog::count();

        $response = $this->actingAs($admin)
            ->post(route('admin.reports.resolve'), [
                'report_id' => 999999,
                'decision' => 'resolved',
                'penalty' => 10,
            ]);

        $response->assertRedirect(route('admin.reports.index'));
        $response->assertSessionHas('error');
        $this->assertSame($logsBefore, AuditLog::count());
    }

    public function test_resolve_report_valid_locks_post_deducts_reputation_and_logs(): void
    {
        $admin = $this->createAdmin();
        $author = User::factory()->create(['reputation' => 40]);
        $reporter = User::factory()->create(['reputation' => 20]);
        $category = Category::create(['name' => 'Công nghệ', 'description' => 'Test']);

        $post = Post::create([
            'user_id' => $author->id,
            'category_id' => $category->id,
            'title' => 'Bài vi phạm',
            'content' => 'Nội dung vi phạm',
            'status' => 'active',
        ]);

        $report = Report::create([
            'post_id' => $post->id,
            'reporter_id' => $reporter->id,
            'reason' => 'Spam nội dung',
            'status' => 'pending',
        ]);

        $response = $this->actingAs($admin)
            ->post(route('admin.reports.resolve'), [
                'report_id' => $report->id,
                'decision' => 'resolved',
                'penalty' => 10,
                'note' => 'Duyệt test',
            ]);

        $response->assertRedirect(route('admin.reports.index'));
        $response->assertSessionHas('success');

        $this->assertSame('resolved', $report->fresh()->status);
        $this->assertSame('locked', $post->fresh()->status);
        $this->assertSame(30, $author->fresh()->reputation);
        $this->assertDatabaseHas('audit_logs', [
            'action' => 'RESOLVE_REPORT',
            'target_table' => 'reports',
            'target_id' => $report->id,
        ]);
    }
}
