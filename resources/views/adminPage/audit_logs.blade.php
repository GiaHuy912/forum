@extends('layouts.app')

@section('title', 'Nhật ký hệ thống (Audit Logs)')

@section('content')
    <div class="d-flex justify-content-between align-items-start flex-wrap gap-2 mb-3">
        <div>
            <h3 class="mb-1 fw-bold" style="color: #104c82;">
                <i class="fa-solid fa-clock-rotate-left me-1"></i> Nhật ký hệ thống (<code>audit_logs</code>)
            </h3>
            <div class="small text-muted">
                Ghi nhận tự động từ Trigger <code>trg_posts_audit_update_log</code> (cũ &rarr; mới) và Transaction <code>sp_tx_resolve_report</code>
            </div>
        </div>
        <span class="badge {{ $isSqlServer ? 'bg-success' : 'bg-warning text-dark' }} px-3 py-2">
            <i class="fa-solid fa-database me-1"></i> {{ $driverLabel }}
        </span>
    </div>

    <div class="d-flex flex-wrap gap-2 mb-3">
        <a href="{{ route('admin.dashboard') }}" class="btn btn-outline-primary btn-sm">
            <i class="fa-solid fa-gauge-high me-1"></i> Tổng quan
        </a>
        <a href="{{ route('admin.posts.index') }}" class="btn btn-outline-primary btn-sm">
            <i class="fa-solid fa-file-lines me-1"></i> Quản lý bài viết
        </a>
        <a href="{{ route('admin.statistics.index') }}" class="btn btn-outline-primary btn-sm">
            <i class="fa-solid fa-chart-column me-1"></i> Thống kê &amp; Uy tín
        </a>
        <a href="{{ route('admin.reports.index') }}" class="btn btn-outline-danger btn-sm">
            <i class="fa-solid fa-flag me-1"></i> Báo cáo vi phạm
        </a>
        <a href="{{ route('admin.audit-logs.index') }}" class="btn btn-dark btn-sm">
            <i class="fa-solid fa-clock-rotate-left me-1"></i> Nhật ký hệ thống
        </a>
    </div>

    <div class="card border-0 shadow-sm">
        <div class="table-responsive">
            <table class="table table-hover align-middle mb-0 small">
                <thead class="table-light">
                    <tr>
                        <th>ID</th>
                        <th>Hành động</th>
                        <th>Bảng / ID</th>
                        <th>Người thực hiện</th>
                        <th>Giá trị cũ (Old)</th>
                        <th>Giá trị mới (New)</th>
                        <th>Mô tả</th>
                        <th>Thời gian</th>
                    </tr>
                </thead>
                <tbody>
                    @forelse ($logs as $log)
                        <tr>
                            <td class="fw-bold">#{{ $log->id }}</td>
                            <td><span class="badge bg-info text-dark">{{ $log->action }}</span></td>
                            <td><code>{{ $log->target_table }}#{{ $log->target_id ?? '-' }}</code></td>
                            <td>{{ $log->user->name ?? 'System' }}</td>
                            <td><code class="text-danger">{{ \Illuminate\Support\Str::limit($log->old_value ?? '-', 80) }}</code></td>
                            <td><code class="text-success">{{ \Illuminate\Support\Str::limit($log->new_value ?? '-', 80) }}</code></td>
                            <td>{{ $log->description }}</td>
                            <td class="text-muted">{{ $log->created_at ? $log->created_at->format('d/m H:i:s') : '-' }}</td>
                        </tr>
                    @empty
                        <tr>
                            <td colspan="8" class="text-center text-muted py-4">Chưa có bản ghi nhật ký nào.</td>
                        </tr>
                    @endforelse
                </tbody>
            </table>
        </div>
    </div>
@endsection
