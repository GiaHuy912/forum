<?php

namespace App\Console\Commands;

use App\Models\User;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

class PrepareForumAdmin extends Command
{
    protected $signature = 'forum:admin-demo';

    protected $description = 'Đặt mật khẩu lần đầu cho tài khoản quản trị mẫu do file 02 tạo trên ForumHQT cục bộ';

    /** Giá trị trong 02_seed_data.sql không xác thực được mật khẩu mẫu. */
    private const ORIGINAL_SEED = '$2y$12$e0MYzXyjpJS7Pd0RVvHwHeF6yG6tB9q6G6wU9Z6M5qW3zV1p5V8zK';

    public function handle(): int
    {
        if (! app()->isLocal() || DB::getDriverName() !== 'sqlsrv' || DB::getDatabaseName() !== 'ForumHQT') {
            $this->error('Chỉ dùng lệnh này cho ForumHQT trên SQL Server trong môi trường local.');

            return self::FAILURE;
        }

        $user = User::where('email', 'admin@test.com')->first();
        if (! $user?->isAdmin()) {
            $this->error('Tài khoản admin@test.com không tồn tại hoặc thiếu quyền quản trị.');

            return self::FAILURE;
        }
        if ($user->password !== self::ORIGINAL_SEED) {
            $this->info('Tài khoản đã được thiết lập. Giữ nguyên mật khẩu hiện tại.');

            return self::SUCCESS;
        }

        $password = $this->secret('Mật khẩu mới cho admin@test.com (ít nhất 10 ký tự)');
        if (mb_strlen((string) $password) < 10 || $password !== $this->secret('Nhập lại mật khẩu')) {
            $this->error('Mật khẩu quá ngắn hoặc hai lần nhập khác nhau.');

            return self::FAILURE;
        }

        $updated = DB::table('users')->where('id', $user->id)->where('password', self::ORIGINAL_SEED)
            ->update(['password' => Hash::make($password), 'remember_token' => null, 'updated_at' => now()]);
        if ($updated !== 1) {
            $this->error('Tài khoản đã thay đổi. Hãy kiểm tra lại.');

            return self::FAILURE;
        }

        $this->info('Đã đặt mật khẩu cho admin@test.com.');

        return self::SUCCESS;
    }
}
