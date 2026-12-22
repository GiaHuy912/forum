<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasColumn('users', 'reputation')) {
            Schema::table('users', function (Blueprint $table) {
                $table->integer('reputation')->default(0)->after('role');
            });

            // Khởi tạo điểm uy tín ban đầu dựa trên số bài viết & bình luận hiện có
            $users = DB::table('users')->select('id', 'role')->get();
            foreach ($users as $user) {
                $postCount = DB::table('posts')->where('user_id', $user->id)->count();
                $commentCount = DB::table('comments')->where('user_id', $user->id)->count();
                $base = $user->role === 'admin' ? 100 : 20;
                $reputation = $base + ($postCount * 5) + ($commentCount * 2);

                DB::table('users')
                    ->where('id', $user->id)
                    ->update(['reputation' => $reputation]);
            }
        }

        if (! Schema::hasTable('reports')) {
            Schema::create('reports', function (Blueprint $table) {
                $table->id();
                $table->foreignId('post_id')->nullable()->constrained('posts')->nullOnDelete();
                $table->foreignId('comment_id')->nullable()->constrained('comments')->nullOnDelete();
                $table->foreignId('reporter_id')->constrained('users')->cascadeOnDelete();
                $table->string('reason', 500);
                $table->string('status', 20)->default('pending');
                $table->foreignId('resolved_by')->nullable()->constrained('users')->nullOnDelete();
                $table->timestamp('resolved_at')->nullable();
                $table->timestamps();
            });
        }

        if (DB::table('reports')->count() === 0 && DB::table('posts')->exists() && DB::table('users')->exists()) {
            $adminId = DB::table('users')->where('role', 'admin')->value('id') ?? DB::table('users')->min('id');
            $reporterId = DB::table('users')->where('id', '!=', $adminId)->value('id') ?? $adminId;
            $postIds = DB::table('posts')->orderBy('id')->limit(3)->pluck('id')->all();

            if (! empty($postIds)) {
                $now = now();
                $rows = [
                    [
                        'post_id' => $postIds[0],
                        'comment_id' => null,
                        'reporter_id' => $reporterId,
                        'reason' => 'Nội dung có dấu hiệu spam liên kết ngoài không phù hợp.',
                        'status' => 'pending',
                        'resolved_by' => null,
                        'resolved_at' => null,
                        'created_at' => $now->copy()->subDays(2),
                        'updated_at' => $now->copy()->subDays(2),
                    ],
                ];

                if (isset($postIds[1])) {
                    $rows[] = [
                        'post_id' => $postIds[1],
                        'comment_id' => null,
                        'reporter_id' => $reporterId,
                        'reason' => 'Tiêu đề bài viết chưa rõ ràng, đề nghị kiểm duyệt lại.',
                        'status' => 'pending',
                        'resolved_by' => null,
                        'resolved_at' => null,
                        'created_at' => $now->copy()->subDay(),
                        'updated_at' => $now->copy()->subDay(),
                    ];
                }

                if (isset($postIds[2])) {
                    $rows[] = [
                        'post_id' => $postIds[2],
                        'comment_id' => null,
                        'reporter_id' => $reporterId,
                        'reason' => 'Thảo luận lạc đề trong chuyên mục.',
                        'status' => 'resolved',
                        'resolved_by' => $adminId,
                        'resolved_at' => $now->copy()->subDays(3),
                        'created_at' => $now->copy()->subDays(4),
                        'updated_at' => $now->copy()->subDays(3),
                    ];
                }

                DB::table('reports')->insert($rows);
            }
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('reports');

        if (Schema::hasColumn('users', 'reputation')) {
            Schema::table('users', function (Blueprint $table) {
                $table->dropColumn('reputation');
            });
        }
    }
};
