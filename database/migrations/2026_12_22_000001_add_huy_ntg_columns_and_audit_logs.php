<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasColumn('categories', 'post_count')) {
            Schema::table('categories', function (Blueprint $table) {
                $table->integer('post_count')->default(0)->after('description');
            });
        }

        if (! Schema::hasColumn('posts', 'status')) {
            Schema::table('posts', function (Blueprint $table) {
                $table->string('status', 20)->default('active')->after('content');
            });
        }

        if (! Schema::hasColumn('posts', 'comment_count')) {
            Schema::table('posts', function (Blueprint $table) {
                $table->integer('comment_count')->default(0)->after('status');
            });
        }

        if (! Schema::hasTable('audit_logs')) {
            Schema::create('audit_logs', function (Blueprint $table) {
                $table->id();
                $table->foreignId('user_id')->nullable()->constrained('users')->nullOnDelete();
                $table->string('action', 100);
                $table->string('target_table', 100);
                $table->unsignedBigInteger('target_id')->nullable();
                $table->text('old_value')->nullable();
                $table->text('new_value')->nullable();
                $table->string('description', 500)->nullable();
                $table->timestamp('created_at')->useCurrent();
            });
        }

        // Đồng bộ dữ liệu đếm ban đầu cho các bản ghi hiện có
        $categoryCounts = DB::table('posts')
            ->select('category_id', DB::raw('COUNT(*) as total'))
            ->whereNotNull('category_id')
            ->groupBy('category_id')
            ->pluck('total', 'category_id');

        DB::table('categories')->update(['post_count' => 0]);
        foreach ($categoryCounts as $categoryId => $total) {
            DB::table('categories')->where('id', $categoryId)->update(['post_count' => (int) $total]);
        }

        $commentCounts = DB::table('comments')
            ->select('post_id', DB::raw('COUNT(*) as total'))
            ->groupBy('post_id')
            ->pluck('total', 'post_id');

        DB::table('posts')->update(['comment_count' => 0]);
        foreach ($commentCounts as $postId => $total) {
            DB::table('posts')->where('id', $postId)->update(['comment_count' => (int) $total]);
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('audit_logs');

        if (Schema::hasColumn('posts', 'comment_count')) {
            Schema::table('posts', function (Blueprint $table) {
                $table->dropColumn('comment_count');
            });
        }

        if (Schema::hasColumn('posts', 'status')) {
            Schema::table('posts', function (Blueprint $table) {
                $table->dropColumn('status');
            });
        }

        if (Schema::hasColumn('categories', 'post_count')) {
            Schema::table('categories', function (Blueprint $table) {
                $table->dropColumn('post_count');
            });
        }
    }
};
