<!DOCTYPE html>
<html lang="vi">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta name="csrf-token" content="{{ csrf_token() }}">
    <title>@yield('title', 'Diễn đàn sinh viên')</title>
    <!-- Tích hợp Bootstrap 5 -->
    <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.2/dist/css/bootstrap.min.css" rel="stylesheet">
    <!-- Font Awesome cho các icon -->
    <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.0.0/css/all.min.css">
    <style>
        body {
            background-color: #f4f5f7;
            font-family: Arial, sans-serif;
        }
        
        /* Phần Header */
        .header-bg {
            background-color: #104c82; /* Màu xanh đặc trưng */
        }
        .logo-text {
            color: white;
            font-size: 1.5rem;
            font-weight: 600;
            text-decoration: none;
            letter-spacing: 1px;
        }
        .main-nav .nav-link {
            color: #d1e2f3;
            font-size: 0.9rem;
            padding: 10px 15px;
        }
        .main-nav .nav-link:hover {
            color: white;
        }
        .main-nav .nav-link.active {
            background-color: white;
            color: #104c82;
            font-weight: bold;
            border-radius: 2px 2px 0 0;
        }
        
        /* Sub Navigation */
        .sub-nav {
            background-color: white;
            border-bottom: 1px solid #ddd;
            font-size: 0.85rem;
        }
        .sub-nav a {
            color: #104c82;
            text-decoration: none;
            padding: 8px 0;
            display: inline-block;
        }

        /* Thẻ bài viết nổi bật */
        .featured-box {
            background: white;
            border: 1px solid #e2e2e2;
            padding: 15px;
            height: 100%;
        }
        .featured-avatar {
            width: 45px;
            height: 45px;
            border-radius: 50%;
            object-fit: cover;
        }

        /* Danh sách bài viết */
        .thread-container {
            background: white;
            border: 1px solid #e2e2e2;
            margin-top: 20px;
        }
        .thread-header {
            background-color: #f8f9fa;
            color: #104c82;
            font-size: 1.1rem;
            padding: 12px 15px;
            border-bottom: 1px solid #e2e2e2;
        }
        .thread-item {
            padding: 12px 15px;
            border-bottom: 1px solid #f0f0f0;
            display: flex;
            align-items: center;
        }
        .thread-item:hover {
            background-color: #f8f9fa;
        }
        .thread-avatar {
            width: 38px;
            height: 38px;
            border-radius: 50%;
        }
        .badge-custom {
            font-size: 0.75rem;
            padding: 3px 6px;
            border-radius: 4px;
            font-weight: normal;
            border: 1px solid transparent;
            margin-right: 5px;
        }
        .badge-green { background-color: #e5f5e5; color: #28a745; border-color: #c3e6c3; }
        .badge-orange { background-color: #fff3cd; color: #856404; border-color: #ffeeba; }
        .badge-blue { background-color: #cce5ff; color: #004085; border-color: #b8daff; }
        
        .thread-title {
            color: #104c82;
            text-decoration: none;
            font-size: 0.95rem;
        }
        .thread-title:hover {
            text-decoration: underline;
        }
        .thread-meta {
            font-size: 0.8rem;
            color: #777;
            margin-top: 3px;
        }
        .thread-stats {
            font-size: 0.8rem;
            color: #666;
            text-align: right;
            white-space: nowrap;
        }
        .last-post {
            font-size: 0.8rem;
            text-align: right;
            min-width: 120px;
        }
        .last-post-avatar {
            width: 20px;
            height: 20px;
            border-radius: 50%;
            vertical-align: middle;
            margin-left: 5px;
        }
    </style>
    <link rel="stylesheet" href="{{ asset('css/style.css') }}">
    @stack('styles')
</head>
<body>

    <!-- Bắt đầu Header -->
    <header class="header-bg pt-2">
        <div class="container">
            <div class="d-flex justify-content-between align-items-end">
                <div class="d-flex align-items-end">
                    <a href="{{ route('posts.index') }}" class="logo-text mb-2 me-4">CỘNG ĐỒNG SINH VIÊN&trade;</a>
                    <ul class="nav main-nav">
                        <li class="nav-item">
                            <a class="nav-link {{ request()->routeIs('posts.index') && !request('category') ? 'active' : '' }}"
                            href="{{ route('posts.index') }}">Trang chủ</a>
                        </li>
                        @foreach ($navCategories as $category)
                            <li class="nav-item">
                                <a class="nav-link {{ (string) request('category') === (string) $category->id ? 'active' : '' }}"
                                href="{{ route('posts.index', ['category' => $category->id]) }}">
                                    <i class="fa-solid fa-newspaper"></i> {{ $category->name }}
                                </a>
                            </li>
                        @endforeach
                    </ul>
                </div>
                <div class="pb-2 d-flex align-items-center gap-3">
                    @auth
                        @if (auth()->user()?->isAdmin())
                            <div class="dropdown d-inline-block">
                                <a class="dropdown-toggle text-decoration-none" href="#" data-bs-toggle="dropdown"
                                   style="background: linear-gradient(135deg, #dc3545, #ff6b6b);
                                          color: #fff;
                                          font-size: 0.85rem;
                                          font-weight: 700;
                                          border-radius: 999px;
                                          padding: 4px 14px;
                                          box-shadow: 0 2px 8px rgba(220, 53, 69, 0.45);">
                                    <i class="fa-solid fa-shield-halved"></i> Quản trị
                                </a>

                                <ul class="dropdown-menu dropdown-menu-end"
                                    style="border: 2px solid #dc3545;
                                           border-radius: 12px;
                                           padding: 6px;
                                           box-shadow: 0 8px 24px rgba(220, 53, 69, 0.25);">
                                    <li>
                                        <a class="dropdown-item" href="{{ route('admin.dashboard') }}"
                                           style="font-weight: 600; color: #b02a37; border-radius: 8px;"
                                           onmouseover="this.style.background='#dc3545'; this.style.color='#fff';"
                                           onmouseout="this.style.background=''; this.style.color='#b02a37';">
                                            <i class="fa-solid fa-gauge-high"></i> Tổng quan quản trị
                                        </a>
                                    </li>
                                    <li>
                                        <a class="dropdown-item" href="{{ route('admin.posts.index') }}"
                                           style="font-weight: 600; color: #b02a37; border-radius: 8px;"
                                           onmouseover="this.style.background='#dc3545'; this.style.color='#fff';"
                                           onmouseout="this.style.background=''; this.style.color='#b02a37';">
                                            <i class="fa-solid fa-file-lines"></i> Quản lý bài viết
                                        </a>
                                    </li>
                                    <li>
                                        <a class="dropdown-item" href="{{ route('admin.categories.index') }}"
                                           style="font-weight: 600; color: #b02a37; border-radius: 8px;"
                                           onmouseover="this.style.background='#dc3545'; this.style.color='#fff';"
                                           onmouseout="this.style.background=''; this.style.color='#b02a37';">
                                            <i class="fa-solid fa-folder-tree"></i> Quản lý chuyên mục
                                        </a>
                                    </li>
                                    <li>
                                        <a class="dropdown-item" href="{{ route('admin.users.index') }}"
                                           style="font-weight: 600; color: #b02a37; border-radius: 8px;"
                                           onmouseover="this.style.background='#dc3545'; this.style.color='#fff';"
                                           onmouseout="this.style.background=''; this.style.color='#b02a37';">
                                            <i class="fa-solid fa-users"></i> Quản lý người dùng
                                        </a>
                                    </li>
                                </ul>
                            </div>
                        @endif
                        <span class="text-white" style="font-size: 0.9rem;">
                            <i class="fa-solid fa-user"></i> {{ auth()->user()->name }}
                        </span>
                        <form method="POST" action="{{ route('logout') }}" class="d-inline m-0">
                            @csrf
                            <button type="submit" class="btn btn-link p-0 text-white text-decoration-none" style="font-size: 0.9rem;">
                                <i class="fa-solid fa-right-from-bracket"></i> Đăng xuất
                            </button>
                        </form>
                    @else
                        <a href="{{ route('login') }}" class="text-white text-decoration-none" style="font-size: 0.9rem;">
                            <i class="fa-solid fa-right-to-bracket"></i> Đăng nhập
                        </a>
                        <a href="{{ route('register') }}" class="text-white text-decoration-none" style="font-size: 0.9rem;">
                            <i class="fa-solid fa-lock"></i> Đăng ký
                        </a>
                    @endauth
                </div>
            </div>
        </div>
    </header>
    <!-- Sub Navigation -->
    <div class="sub-nav mb-3">
        <div class="container">
            @auth
                <a href="{{ route('posts.create', ['category' => request('category')]) }}">Bài viết mới</a>
            @else
                <a href="{{ route('login') }}">Đăng nhập để đăng bài</a>
            @endauth
        </div>
    </div>

    <!-- Nội dung chính -->
    <main class="container mb-5">

        <!-- Thông báo flash -->
        @foreach(['success' => 'success', 'error' => 'danger', 'status' => 'info'] as $key => $type)
            @if(session($key))
                <div class="alert alert-{{ $type }} alert-dismissible fade show" role="alert">
                    {{ session($key) }}
                    <button type="button" class="btn-close" data-bs-dismiss="alert"></button>
                </div>
            @endif
        @endforeach

        @yield('content')
    </main>

    <!-- Script Bootstrap -->
    <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.2/dist/js/bootstrap.bundle.min.js"></script>
</body>
</html>