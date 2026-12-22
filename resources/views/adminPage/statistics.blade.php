@extends('layouts.app')

@section('title', 'Thống kê & Xếp hạng uy tín')

@section('content')
    <div class="d-flex justify-content-between align-items-start flex-wrap gap-2 mb-3">
        <div>
            <h3 class="mb-1 fw-bold" style="color: #104c82;">
                <i class="fa-solid fa-chart-column me-1"></i> Thống kê diễn đàn &amp; Xếp hạng uy tín
            </h3>
            <div class="small text-muted">
                Phân hệ Trần Đức Thiện &middot; <code>sp_get_forum_dashboard_report</code>, <code>vw_user_activity_ranking</code>, <code>fn_calc_user_reputation</code>
            </div>
        </div>
        <span class="badge {{ $isSqlServer ? 'bg-success' : 'bg-warning text-dark' }} px-3 py-2">
            <i class="fa-solid fa-database me-1"></i> {{ $driverLabel }}
        </span>
    </div>

    <div class="d-flex flex-wrap gap-2 mb-4">
        <a href="{{ route('admin.dashboard') }}" class="btn btn-outline-primary btn-sm">
            <i class="fa-solid fa-gauge-high me-1"></i> Tổng quan
        </a>
        <a href="{{ route('admin.posts.index') }}" class="btn btn-outline-primary btn-sm">
            <i class="fa-solid fa-file-lines me-1"></i> Quản lý bài viết
        </a>
        <a href="{{ route('admin.categories.index') }}" class="btn btn-outline-primary btn-sm">
            <i class="fa-solid fa-folder-tree me-1"></i> Chuyên mục
        </a>
        <a href="{{ route('admin.statistics.index') }}" class="btn btn-primary btn-sm">
            <i class="fa-solid fa-chart-column me-1"></i> Thống kê &amp; Uy tín
        </a>
        <a href="{{ route('admin.reports.index') }}" class="btn btn-outline-danger btn-sm">
            <i class="fa-solid fa-flag me-1"></i> Báo cáo vi phạm
        </a>
        <a href="{{ route('admin.audit-logs.index') }}" class="btn btn-outline-dark btn-sm">
            <i class="fa-solid fa-clock-rotate-left me-1"></i> Nhật ký hệ thống
        </a>
    </div>

    <div class="row g-4 mb-4">
        <div class="col-lg-6">
            <div class="card border-0 shadow-sm h-100">
                <div class="card-header bg-white fw-semibold">
                    <i class="fa-solid fa-chart-bar text-primary me-1"></i>
                    Bài viết &amp; Bình luận theo Chuyên mục
                </div>
                <div class="card-body">
                    <canvas id="categoryChart" height="220"></canvas>
                </div>
            </div>
        </div>

        <div class="col-lg-6">
            <div class="card border-0 shadow-sm h-100">
                <div class="card-header bg-white d-flex justify-content-between align-items-center">
                    <span class="fw-semibold">
                        <i class="fa-solid fa-chart-line text-success me-1"></i>
                        Hoạt động {{ $months }} tháng gần nhất
                    </span>
                    <form method="GET" action="{{ route('admin.statistics.index') }}" class="d-flex align-items-center gap-1">
                        <select name="months" class="form-select form-select-sm" onchange="this.form.submit()">
                            <option value="3" @selected($months === 3)>3 tháng</option>
                            <option value="6" @selected($months === 6)>6 tháng</option>
                            <option value="12" @selected($months === 12)>12 tháng</option>
                        </select>
                    </form>
                </div>
                <div class="card-body">
                    <canvas id="monthlyChart" height="220"></canvas>
                </div>
            </div>
        </div>
    </div>

    <div class="card border-0 shadow-sm mb-4">
        <div class="card-header bg-white d-flex justify-content-between align-items-center flex-wrap gap-2">
            <span class="fw-semibold">
                <i class="fa-solid fa-trophy text-warning me-1"></i>
                Bảng xếp hạng hoạt động &amp; uy tín (<code>vw_user_activity_ranking</code>)
            </span>
            <span class="small text-muted">
                Công thức <code>fn_calc_user_reputation</code>: Bài &times; 5 + Bình luận &times; 2 &minus; Vi phạm &times; 10
            </span>
        </div>
        <div class="table-responsive">
            <table class="table table-hover align-middle mb-0">
                <thead class="table-light">
                    <tr>
                        <th class="text-center">Hạng</th>
                        <th>Thành viên</th>
                        <th>Vai trò</th>
                        <th class="text-center">Bài viết</th>
                        <th class="text-center">Bình luận</th>
                        <th class="text-center">Vi phạm</th>
                        <th class="text-center">Uy tín (DB)</th>
                        <th class="text-center">Uy tín (Function)</th>
                    </tr>
                </thead>
                <tbody>
                    @foreach ($ranking as $row)
                        <tr>
                            <td class="text-center fw-bold">#{{ $row->activity_rank }}</td>
                            <td>
                                <div class="fw-semibold">{{ $row->user_name }}</div>
                                <div class="small text-muted">{{ $row->email }}</div>
                            </td>
                            <td><span class="badge bg-secondary">{{ $row->role_name }}</span></td>
                            <td class="text-center">{{ $row->total_posts }}</td>
                            <td class="text-center">{{ $row->total_comments }}</td>
                            <td class="text-center">
                                @if ($row->violation_count > 0)
                                    <span class="badge bg-danger">{{ $row->violation_count }}</span>
                                @else
                                    <span class="text-muted">0</span>
                                @endif
                            </td>
                            <td class="text-center fw-semibold">{{ $row->stored_reputation }}</td>
                            <td class="text-center fw-bold text-primary">{{ $row->calculated_reputation }}</td>
                        </tr>
                    @endforeach
                </tbody>
            </table>
        </div>
    </div>

    <div class="card border-0 shadow-sm">
        <div class="card-header bg-white fw-semibold">
            <i class="fa-solid fa-lock text-warning me-1"></i>
            Khóa hàng loạt bài viết cũ (Transaction phụ: <code>sp_tx_lock_old_posts</code>)
        </div>
        <div class="card-body">
            <form method="POST" action="{{ route('admin.posts.lock-old') }}" class="row g-2 align-items-end">
                @csrf
                <div class="col-auto">
                    <label class="form-label small fw-semibold mb-1">Khóa bài đang active cũ hơn (ngày):</label>
                    <input type="number" name="days_old" value="30" min="1" max="3650" class="form-control form-control-sm" style="width: 140px;">
                </div>
                <div class="col-auto">
                    <button type="submit" class="btn btn-warning btn-sm">
                        <i class="fa-solid fa-lock me-1"></i> Chạy sp_tx_lock_old_posts
                    </button>
                </div>
            </form>
        </div>
    </div>

    <script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.3/dist/chart.umd.min.js"></script>
    <script>
        const catData = @json($analytics['categories']->values());
        const monthlyData = @json($analytics['monthly']->values());

        new Chart(document.getElementById('categoryChart'), {
            type: 'bar',
            data: {
                labels: catData.map(c => c.category_name),
                datasets: [
                    {
                        label: 'Tổng bài viết',
                        data: catData.map(c => c.total_posts),
                        backgroundColor: 'rgba(16, 76, 130, 0.8)'
                    },
                    {
                        label: 'Bài bị khóa',
                        data: catData.map(c => c.locked_posts),
                        backgroundColor: 'rgba(220, 53, 69, 0.8)'
                    },
                    {
                        label: 'Tổng bình luận',
                        data: catData.map(c => c.total_comments),
                        backgroundColor: 'rgba(25, 135, 84, 0.7)'
                    }
                ]
            },
            options: { responsive: true, scales: { y: { beginAtZero: true, ticks: { precision: 0 } } } }
        });

        new Chart(document.getElementById('monthlyChart'), {
            type: 'line',
            data: {
                labels: monthlyData.map(m => m.month_label),
                datasets: [
                    {
                        label: 'Bài viết mới',
                        data: monthlyData.map(m => m.post_count),
                        borderColor: '#104c82',
                        backgroundColor: 'rgba(16, 76, 130, 0.15)',
                        tension: 0.25,
                        fill: true
                    },
                    {
                        label: 'Bình luận mới',
                        data: monthlyData.map(m => m.comment_count),
                        borderColor: '#198754',
                        tension: 0.25
                    },
                    {
                        label: 'Báo cáo vi phạm',
                        data: monthlyData.map(m => m.report_count),
                        borderColor: '#dc3545',
                        tension: 0.25
                    }
                ]
            },
            options: { responsive: true, scales: { y: { beginAtZero: true, ticks: { precision: 0 } } } }
        });
    </script>
@endsection
