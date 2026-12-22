@extends('layouts.app')

@section('title', 'Tổng quan quản trị')

@section('content')
    <div class="d-flex justify-content-between align-items-start flex-wrap gap-2 mb-3">
        <div>
            <h3 class="mb-1 fw-bold" style="color: #104c82;">
                <i class="fa-solid fa-gauge-high me-1"></i> Tổng quan quản trị
            </h3>
            <div class="small text-muted">
                Phân hệ Nguyễn Thạc Gia Huy (Nhóm trưởng) &middot; ERD 9 bảng
            </div>
        </div>
        <span class="badge {{ $isSqlServer ? 'bg-success' : 'bg-warning text-dark' }} px-3 py-2">
            <i class="fa-solid fa-database me-1"></i> {{ $driverLabel }}
        </span>
    </div>

    <div class="d-flex flex-wrap gap-2 mb-4">
        <a href="{{ route('admin.dashboard') }}" class="btn btn-primary btn-sm">
            <i class="fa-solid fa-gauge-high me-1"></i> Tổng quan
        </a>
        <a href="{{ route('admin.posts.index') }}" class="btn btn-outline-primary btn-sm">
            <i class="fa-solid fa-file-lines me-1"></i> Quản lý bài viết
        </a>
        <a href="{{ route('admin.categories.index') }}" class="btn btn-outline-primary btn-sm">
            <i class="fa-solid fa-folder-tree me-1"></i> Chuyên mục &amp; post_count
        </a>
        <a href="{{ route('admin.users.index') }}" class="btn btn-outline-secondary btn-sm">
            <i class="fa-solid fa-users me-1"></i> Quản lý người dùng
        </a>
        <a href="{{ route('admin.statistics.index') }}" class="btn btn-outline-primary btn-sm">
            <i class="fa-solid fa-chart-column me-1"></i> Thống kê &amp; Uy tín
        </a>
        <a href="{{ route('admin.reports.index') }}" class="btn btn-outline-danger btn-sm">
            <i class="fa-solid fa-flag me-1"></i> Báo cáo vi phạm
        </a>
        <a href="{{ route('admin.audit-logs.index') }}" class="btn btn-outline-dark btn-sm">
            <i class="fa-solid fa-clock-rotate-left me-1"></i> Nhật ký hệ thống
        </a>
    </div>

    {{-- Thẻ thống kê KPI --}}
    <div class="row g-3 mb-4">
        <div class="col-6 col-md-4 col-lg-2">
            <div class="card border-0 shadow-sm h-100">
                <div class="card-body">
                    <div class="text-muted small">Bài viết</div>
                    <div class="fs-3 fw-bold text-primary">{{ $stats['posts'] }}</div>
                </div>
            </div>
        </div>
        <div class="col-6 col-md-4 col-lg-2">
            <div class="card border-0 shadow-sm h-100">
                <div class="card-body">
                    <div class="text-muted small">Chuyên mục</div>
                    <div class="fs-3 fw-bold text-info">{{ $stats['categories'] }}</div>
                </div>
            </div>
        </div>
        <div class="col-6 col-md-4 col-lg-2">
            <div class="card border-0 shadow-sm h-100">
                <div class="card-body">
                    <div class="text-muted small">Thành viên</div>
                    <div class="fs-3 fw-bold text-success">{{ $stats['users'] }}</div>
                </div>
            </div>
        </div>
        <div class="col-6 col-md-4 col-lg-2">
            <div class="card border-0 shadow-sm h-100">
                <div class="card-body">
                    <div class="text-muted small">Bình luận</div>
                    <div class="fs-3 fw-bold text-secondary">{{ $stats['comments'] }}</div>
                </div>
            </div>
        </div>
        <div class="col-6 col-md-4 col-lg-2">
            <div class="card border-0 shadow-sm h-100">
                <div class="card-body">
                    <div class="text-muted small">Bài bị khóa</div>
                    <div class="fs-3 fw-bold text-warning">{{ $stats['locked_posts'] }}</div>
                </div>
            </div>
        </div>
        <div class="col-6 col-md-4 col-lg-2">
            <div class="card border-0 shadow-sm h-100">
                <div class="card-body">
                    <div class="text-muted small">Lượt chuyển CM</div>
                    <div class="fs-3 fw-bold text-danger">{{ $stats['transfers'] }}</div>
                </div>
            </div>
        </div>
    </div>

    <div class="row g-4 mb-4">
        {{-- Đối chiếu Trigger post_count và Function fn_count_posts_in_category --}}
        <div class="col-lg-6">
            <div class="card border-0 shadow-sm h-100">
                <div class="card-header bg-white d-flex justify-content-between align-items-center">
                    <span class="fw-semibold">
                        <i class="fa-solid fa-folder-tree text-primary me-1"></i>
                        Chuyên mục &amp; đối chiếu <code>post_count</code>
                    </span>
                    <a href="{{ route('admin.categories.index') }}" class="small text-decoration-none">Xem chi tiết</a>
                </div>
                <div class="table-responsive">
                    <table class="table table-hover align-middle mb-0">
                        <thead class="table-light">
                            <tr>
                                <th>ID</th>
                                <th>Chuyên mục</th>
                                <th class="text-center"><code>post_count</code></th>
                                <th class="text-center"><code>fn_count</code></th>
                                <th class="text-center">Trạng thái</th>
                            </tr>
                        </thead>
                        <tbody>
                            @forelse ($categories as $cat)
                                <tr>
                                    <td>#{{ $cat->id }}</td>
                                    <td>
                                        <a href="{{ route('admin.posts.index', ['category' => $cat->id]) }}" class="text-decoration-none fw-medium">
                                            {{ $cat->name }}
                                        </a>
                                    </td>
                                    <td class="text-center fw-bold">{{ $cat->stored_post_count }}</td>
                                    <td class="text-center">{{ $cat->actual_post_count }}</td>
                                    <td class="text-center">
                                        @if ($cat->is_synced)
                                            <span class="badge bg-success-subtle text-success border border-success-subtle">KHỚP</span>
                                        @else
                                            <span class="badge bg-danger-subtle text-danger border border-danger-subtle">LỆCH</span>
                                        @endif
                                    </td>
                                </tr>
                            @empty
                                <tr>
                                    <td colspan="5" class="text-center text-muted py-3">Chưa có chuyên mục.</td>
                                </tr>
                            @endforelse
                        </tbody>
                    </table>
                </div>
            </div>
        </div>

        {{-- Lịch sử chuyển chuyên mục (audit_logs) --}}
        <div class="col-lg-6">
            <div class="card border-0 shadow-sm h-100">
                <div class="card-header bg-white d-flex justify-content-between align-items-center">
                    <span class="fw-semibold">
                        <i class="fa-solid fa-clock-rotate-left text-danger me-1"></i>
                        Nhật ký chuyển chuyên mục (<code>audit_logs</code>)
                    </span>
                    <span class="badge bg-light text-dark border">Transaction</span>
                </div>
                <div class="list-group list-group-flush">
                    @forelse ($recentTransfers as $log)
                        <div class="list-group-item">
                            <div class="d-flex justify-content-between align-items-start gap-2">
                                <div class="small fw-medium">{{ $log->description }}</div>
                                <small class="text-muted text-nowrap">{{ $log->created_at?->format('d/m H:i') }}</small>
                            </div>
                            <div class="small text-muted mt-1">
                                Người thực hiện: <strong>{{ $log->user->name ?? 'Hệ thống' }}</strong>
                                &middot; <code>{{ $log->action }}</code>
                            </div>
                        </div>
                    @empty
                        <div class="list-group-item text-muted text-center py-4">
                            Chưa có lượt chuyển chuyên mục nào. Vào <a href="{{ route('admin.posts.index') }}">Quản lý bài viết</a> để thử nghiệm Transaction.
                        </div>
                    @endforelse
                </div>
            </div>
        </div>
    </div>

    {{-- Bài viết mới nhất từ vw_post_overview --}}
    <div class="card border-0 shadow-sm mb-4">
        <div class="card-header bg-white d-flex justify-content-between align-items-center">
            <span class="fw-semibold">
                <i class="fa-solid fa-table-list text-primary me-1"></i>
                Bài viết mới nhất (<code>vw_post_overview</code>)
            </span>
            <a href="{{ route('admin.posts.index') }}" class="btn btn-sm btn-outline-primary">
                Tìm kiếm &amp; chuyển chuyên mục
            </a>
        </div>
        <div class="table-responsive">
            <table class="table table-hover align-middle mb-0">
                <thead class="table-light">
                    <tr>
                        <th>ID</th>
                        <th>Tiêu đề</th>
                        <th>Chuyên mục</th>
                        <th>Tác giả</th>
                        <th class="text-center">Bình luận</th>
                        <th class="text-center">Trạng thái</th>
                        <th>Ngày tạo</th>
                    </tr>
                </thead>
                <tbody>
                    @forelse ($recentPosts as $post)
                        <tr>
                            <td>#{{ $post->id }}</td>
                            <td>
                                <a href="{{ route('posts.show', $post->id) }}" class="text-decoration-none fw-medium">
                                    {{ \Illuminate\Support\Str::limit($post->title, 65) }}
                                </a>
                            </td>
                            <td><span class="badge bg-primary-subtle text-primary">{{ $post->category_name }}</span></td>
                            <td>{{ $post->author_name }}</td>
                            <td class="text-center">{{ $post->comment_count }}</td>
                            <td class="text-center">
                                @if ($post->status === 'locked')
                                    <span class="badge bg-warning text-dark">locked</span>
                                @elseif ($post->status === 'hidden')
                                    <span class="badge bg-secondary">hidden</span>
                                @else
                                    <span class="badge bg-success">active</span>
                                @endif
                            </td>
                            <td class="small text-muted">{{ $post->created_at?->format('d/m/Y H:i') }}</td>
                        </tr>
                    @empty
                        <tr>
                            <td colspan="7" class="text-center text-muted py-3">Chưa có bài viết nào.</td>
                        </tr>
                    @endforelse
                </tbody>
            </table>
        </div>
    </div>

    {{-- Tóm tắt 5 đối tượng SQL Server phụ trách --}}
    <div class="card border-0 shadow-sm">
        <div class="card-header bg-white fw-semibold">
            <i class="fa-solid fa-layer-group text-success me-1"></i>
            5 đối tượng SQL Server phụ trách (<code>database/sql/03_huy_ntg_objects.sql</code>)
        </div>
        <div class="card-body py-2">
            <div class="row g-2 small">
                <div class="col-md-4"><strong>View:</strong> <code>vw_post_overview</code></div>
                <div class="col-md-4"><strong>Function:</strong> <code>fn_count_posts_in_category</code></div>
                <div class="col-md-4"><strong>SP:</strong> <code>sp_search_posts</code></div>
                <div class="col-md-6"><strong>Trigger:</strong> <code>trg_posts_sync_category_count</code></div>
                <div class="col-md-6"><strong>Transaction:</strong> <code>sp_tx_transfer_post_category</code> (<code>UPDLOCK/HOLDLOCK</code>)</div>
            </div>
        </div>
    </div>
@endsection
