<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (DB::getDriverName() !== 'sqlite') {
            return;
        }

        Schema::table('comments', function (Blueprint $table) {
            $table->index(['user_id', 'created_at'], 'comments_user_created_idx');
        });
        Schema::table('audit_logs', function (Blueprint $table) {
            $table->index(['user_id', 'action', 'created_at'], 'audit_comment_submissions_idx');
        });

        // Keep the submission time, not a copy of the text, even when a branch is deleted.
        DB::unprepared(<<<'SQL'
            CREATE TRIGGER comments_log_submission AFTER INSERT ON comments
            BEGIN
                INSERT INTO audit_logs (user_id, action, target_table, target_id, description, created_at)
                VALUES (NEW.user_id, 'CREATE_COMMENT', 'comments', NEW.id,
                        'Bình luận trong bài #' || NEW.post_id, COALESCE(NEW.created_at, CURRENT_TIMESTAMP));
            END;
            SQL);
    }

    public function down(): void
    {
        if (DB::getDriverName() !== 'sqlite') {
            return;
        }

        DB::statement('DROP TRIGGER IF EXISTS comments_log_submission');
        Schema::table('audit_logs', function (Blueprint $table) {
            $table->dropIndex('audit_comment_submissions_idx');
        });
        Schema::table('comments', function (Blueprint $table) {
            $table->dropIndex('comments_user_created_idx');
        });
    }
};
