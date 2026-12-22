<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        if (DB::getDriverName() !== 'sqlite') {
            return;
        }

        // SQLite fires a row trigger for each reply removed by ON DELETE CASCADE.
        DB::unprepared(<<<'SQL'
            CREATE INDEX comments_post_parent_idx ON comments (post_id, parent_id);
            CREATE INDEX comments_parent_idx ON comments (parent_id);

            UPDATE posts SET comment_count = (SELECT COUNT(*) FROM comments WHERE post_id = posts.id);

            CREATE TRIGGER comments_count_insert AFTER INSERT ON comments
            BEGIN
                UPDATE posts SET comment_count = comment_count + 1 WHERE id = NEW.post_id;
            END;

            CREATE TRIGGER comments_count_delete AFTER DELETE ON comments
            BEGIN
                UPDATE posts SET comment_count = comment_count - 1 WHERE id = OLD.post_id;
            END;

            CREATE TRIGGER comments_count_move AFTER UPDATE OF post_id ON comments
            WHEN NEW.post_id <> OLD.post_id
            BEGIN
                UPDATE posts SET comment_count = comment_count - 1 WHERE id = OLD.post_id;
                UPDATE posts SET comment_count = comment_count + 1 WHERE id = NEW.post_id;
            END;
            SQL);
    }

    public function down(): void
    {
        if (DB::getDriverName() !== 'sqlite') {
            return;
        }

        DB::unprepared(<<<'SQL'
            DROP TRIGGER IF EXISTS comments_count_move;
            DROP TRIGGER IF EXISTS comments_count_delete;
            DROP TRIGGER IF EXISTS comments_count_insert;
            DROP INDEX IF EXISTS comments_parent_idx;
            DROP INDEX IF EXISTS comments_post_parent_idx;
            SQL);
    }
};
