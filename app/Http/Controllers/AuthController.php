<?php

namespace App\Http\Controllers;

use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

class AuthController extends Controller
{
    // ---------- ĐĂNG KÝ ----------

    // GET /register: chỉ trả về form
    public function showRegister()
    {
        return view('auth.register');
    }

    // POST /register: nhận dữ liệu form, kiểm tra, tạo user
    public function register(Request $request)
    {
        // validate: nếu sai, Laravel tự quay lại form kèm lỗi ($errors)
        // và giữ lại giá trị cũ (old()). Chỉ khi đúng mới chạy tiếp.
        $data = $request->validate([
            'name' => ['required', 'string', 'max:255'],
            'email' => ['required', 'email', 'max:255', 'unique:users,email'], // chưa tồn tại trong bảng users
            'password' => ['required', 'string', 'min:8', 'confirmed'],           // confirmed: cần ô password_confirmation
        ], [
            // Mảng thứ 2: thông báo tiếng Việt, dạng 'ô.rule' => 'nội dung'
            'name.required' => 'Vui lòng nhập tên hiển thị.',
            'name.max' => 'Tên hiển thị tối đa 255 ký tự.',
            'email.required' => 'Vui lòng nhập email.',
            'email.email' => 'Email không đúng định dạng.',
            'email.max' => 'Email tối đa 255 ký tự.',
            'email.unique' => 'Email này đã được đăng ký.',
            'password.required' => 'Vui lòng nhập mật khẩu.',
            'password.min' => 'Mật khẩu phải có ít nhất 8 ký tự.',
            'password.confirmed' => 'Mật khẩu nhập lại không khớp.',
        ]);

        // Tạo user. Chỉ lấy đúng 3 trường đã validate, KHÔNG lấy role từ form,
        // nên người dùng không thể tự gửi role=admin. Cột role tự mặc định 'user'.
        // Hash::make: băm mật khẩu một chiều, không bao giờ lưu mật khẩu thô.
        $attributes = [
            'name' => $data['name'],
            'email' => $data['email'],
            'password' => Hash::make($data['password']),
        ];

        if (DB::getDriverName() === 'sqlsrv') {
            $attributes['role_id'] = (int) (DB::table('roles')->where('name', 'member')->value('id') ?? 3);
        }

        $user = User::create($attributes);

        // Đăng nhập luôn cho user vừa tạo (lưu id user vào session)
        Auth::login($user);

        // Đổi session ID để chống tấn công session fixation
        $request->session()->regenerate();

        // with('success', ...) = flash message: chỉ tồn tại đúng 1 request kế tiếp
        return redirect('/')->with('success', 'Đăng ký thành công');
    }

    // ---------- ĐĂNG NHẬP ----------

    // GET /login: chỉ trả về form
    public function showLogin()
    {
        return view('auth.login');
    }

    // POST /login: kiểm tra email + mật khẩu
    public function login(Request $request)
    {
        $credentials = $request->validate([
            'email' => ['required', 'email'],
            'password' => ['required'],
        ], [
            'email.required' => 'Vui lòng nhập email.',
            'email.email' => 'Email không đúng định dạng.',
            'password.required' => 'Vui lòng nhập mật khẩu.',
        ]);

        // Auth::attempt: tìm user theo email, so mật khẩu với hash trong DB.
        // Tham số thứ 2 (true/false) = "ghi nhớ đăng nhập": nếu true, Laravel
        // sinh remember_token lưu vào bảng users và đặt cookie dài hạn.
        // $request->boolean('remember') đọc checkbox name="remember" ở form.
        if (Auth::attempt($credentials, $request->boolean('remember'))) {
            $request->session()->regenerate(); // chống session fixation
            return redirect('/')->with('success', 'Đăng nhập thành công');
        }

        // Sai: quay lại form, báo lỗi ở ô email, giữ lại email đã nhập
        // (không giữ mật khẩu, và cố ý không nói rõ sai email hay sai mật khẩu).
        return back()
            ->withErrors(['email' => 'Email hoặc mật khẩu không đúng'])
            ->onlyInput('email');
    }

    // ---------- ĐĂNG XUẤT ----------

    public function logout(Request $request)
    {
        Auth::logout();                          // bỏ trạng thái đăng nhập
        $request->session()->invalidate();       // hủy session cũ
        $request->session()->regenerateToken();  // đổi token CSRF

        return redirect('/')->with('success', 'Đã đăng xuất');
    }
}