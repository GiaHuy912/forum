@extends('layouts.app')

@section('title', 'Kiểm duyệt báo cáo vi phạm')

@section('content')
    <div class="d-flex justify-content-between align-items-start flex-wrap gap-2 mb-3">
        <div>
            <h3 class="mb-1 fw-bold" style="color: #104c82;">
                <i class="fa-solid fa-flag me-1"></i> Kiểm duyệt Báo cáo vi phạm
            </h3>
            <div class="small text-muted">
                Transaction <code>sp_tx_resolve_report</code> &middot; Duyệt báo cáo, khóa bài, trừ uy tín &amp; ghi <code>audit_logs</code> nguyên tử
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
        <a href="{{ route('admin.reports.index') }}" class="btn btn-danger btn-sm">
            <i class="fa-solid fa-flag me-1"></i> Báo cáo vi phạm
        </a>
        <a href="{{ route('admin.audit-logs.index') }}" class="btn btn-outline-dark btn-sm">
            <i class="fa-solid fa-clock-rotate-left me-1"></i> Nhật ký hệ thống
        </a>
    </div>

    {{-- Khối demo ROLLBACK nhanh cho giảng viên xem --}}
    <div class="card border-danger-subtle bg-light mb-3">
        <div class="card-body d-flex justify-content-between align-items-center flex-wrap gap-2 py-2">
            <div class="small">
                <strong class="text-danger"><i class="fa-solid fa-rotate-left me-1"></i> Demo kiểm chứng ROLLBACK:</strong>
                Gửi ID báo cáo không tồn tại (<code>999999</code>) vào <code>sp_tx_resolve_report</code> để chứng minh giao tác tự hủy sạch.
            </div>
            <form method="POST" action="{{ route('admin.reports.resolve') }}">
                @csrf
                <input type="hidden" name="report_id" value="999999">
                <input type="hidden" name="decision" value="resolved">
                <input type="hidden" name="penalty" value="10">
                <input type="hidden" name="note" value="Demo test ROLLBACK với ID sai">
                <button type="submit" class="btn btn-outline-danger btn-sm">
                    <i class="fa-solid fa-bug me-1"></i> Test ROLLBACK (ID = 999999)
                </button>
            </form>
        </div>
    </div>

    <div class="card border-0 shadow-sm">
        <div class="card-header bg-white d-flex justify-content-between align-items-center flex-wrap gap-2">
            <span class="fw-semibold">Danh sách báo cáo ({{ $reports->count() }})</span>
            <form method="GET" action="{{ route('admin.reports.index') }}" class="d-flex gap-2">
                <select name="status" class="form-select form-select-sm" onchange="this.form.submit()">
                    <option value="">-- Tất cả trạng thái --</option>
                    <option value="pending" @selected($status === 'pending')>pending (Chờ xử lý)</option>
                    <option value="resolved" @selected($status === 'resolved')>resolved (Đã duyệt)</option>
                    <option value="rejected" @selected($status === 'rejected')>rejected (Đã từ chối)</option>
                </select>
            </form>
        </div>
        <div class="table-responsive">
            <table class="table table-hover align-middle mb-0">
                <thead class="table-light">
                    <tr>
                        <th>ID</th>
                        <th>Đối tượng bị báo cáo</th>
                        <th>Người báo cáo</th>
                        <th>Lý do</th>
                        <th>Trạng thái</th>
                        <th>Xử lý (<code>sp_tx_resolve_report</code>)</th>
                    </tr>
                </thead>
                <tbody>
                    @forelse ($reports as $report)
                        <tr>
                            <td class="fw-bold">#{{ $report->id }}</td>
                            <td>
                                @if ($report->post)
                                    <div class="fw-semibold">
                                        Bài #{{ $report->post->id }}: {{ $report->post->title }}
                                    </div>
                                    <div class="small text-muted">
                                        Tác giả: {{ $report->post->user->name ?? 'N/A' }}
                                        (Uy tín: <strong>{{ $report->post->user->reputation ?? 0 }}</strong>)
                                        &middot; Trạng thái bài:
                                        <span class="badge {{ ($report->post->status ?? 'active') === 'locked' ? 'bg-danger' : 'bg-success' }}">
                                            {{ $report->post->status ?? 'active' }}
                                        </span>
                                    </div>
                                @elseif ($report->comment)
                                    <div>Bình luận #{{ $report->comment->id }}: {{ \Illuminate\Support\Str::limit($report->comment->content, 70) }}</div>
                                @else
                                    <span class="text-muted">Không xác định</span>
                                @endif
                            </td>
                            <td class="small">{{ $report->reporter->name ?? 'N/A' }}</td>
                            <td class="small">{{ $report->reason }}</td>
                            <td>
                                @if ($report->status === 'pending')
                                    <span class="badge bg-warning text-dark">pending</span>
                                @elseif ($report->status === 'resolved')
                                    <span class="badge bg-success">resolved</span>
                                @else
                                    <span class="badge bg-secondary">rejected</span>
                                @endif
                            </td>
                            <td>
                                @if ($report->status === 'pending')
                                    <div class="d-flex flex-wrap gap-1">
                                        <form method="POST" action="{{ route('admin.reports.resolve') }}">
                                            @csrf
                                            <input type="hidden" name="report_id" value="{{ $report->id }}">
                                            <input type="hidden" name="decision" value="resolved">
                                            <input type="hidden" name="penalty" value="10">
                                            <button type="submit" class="btn btn-danger btn-sm">
                                                <i class="fa-solid fa-gavel me-1"></i> Duyệt &amp; Khóa bài (-10đ)
                                            </button>
                                        </form>
                                        <form method="POST" action="{{ route('admin.reports.resolve') }}">
                                            @csrf
                                            <input type="hidden" name="report_id" value="{{ $report->id }}">
                                            <input type="hidden" name="decision" value="rejected">
                                            <input type="hidden" name="penalty" value="0">
                                            <button type="submit" class="btn btn-outline-secondary btn-sm">
                                                Từ chối
                                            </button>
                                        </form>
                                    </div>
                                @else
                                    <div class="small text-muted">
                                        Bởi: {{ $report->resolver->name ?? 'Admin' }}
                                        @if ($report->resolved_at)
                                            <br>{{ $report->resolved_at->format('d/m/Y H:i') }}
                                        @endif
                                    </div>
                                @endif
                            </td>
                        </tr>
                    @empty
                        <tr>
                            <td colspan="6" class="text-center text-muted py-4">Chưa có báo cáo vi phạm nào.</td>
                        </tr>
                    @endforelse
                </tbody>
            </table>
        </div>
    </div>
@endsection
