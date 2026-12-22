<?php

namespace Database\Seeders;

use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;

class CommentDemoSeeder extends Seeder
{
    public function run(): void
    {
        if (DB::getDriverName() !== 'sqlite') {
            $this->command->warn('Bộ mẫu này chỉ dành cho SQLite. Trên SQL Server hãy dùng script 08.');

            return;
        }

        $admin = User::where('email', 'admin@test.com')->firstOrFail();
        $member = User::where('email', 'ha@test.com')->firstOrFail();

        DB::transaction(function () use ($admin, $member) {
            $open = $admin->posts()->firstOrCreate(['title' => 'Thảo luận: cách ôn thi SQL Server'], [
                'content' => 'Bạn thường luyện tập câu lệnh SQL và giao dịch bằng cách nào?',
                'status' => 'active',
            ]);
            $locked = $admin->posts()->firstOrCreate(['title' => 'Đã chốt danh sách nhóm thực hành CSDL'], [
                'content' => 'Danh sách đã được xác nhận. Chủ đề này không nhận thêm bình luận.',
                'status' => 'locked',
            ]);

            if ($open->wasRecentlyCreated) {
                $root = $open->comments()->create(['user_id' => $admin->id, 'content' => 'Có cách nào kiểm tra ROLLBACK không?']);
                $reply = $open->comments()->create(['user_id' => $member->id, 'parent_id' => $root->id, 'content' => 'Bạn thử xóa một nhánh rồi hoàn tác trong cùng giao dịch nhé.']);
                $open->comments()->create(['user_id' => $admin->id, 'parent_id' => $reply->id, 'content' => 'Mình sẽ đối chiếu cả số bình luận trước và sau.']);
                $open->comments()->create(['user_id' => $member->id, 'content' => 'Mình thường luyện thêm các câu JOIN.']);
            }

            $this->command->info("Bài mở: /posts/{$open->id} | Bài khóa: /posts/{$locked->id}");
        });
    }
}
