@extends('layouts.app')

@section('title', 'Chuyên mục & post_count')

@section('content')
    <div class="d-flex justify-content-between align-items-start flex-wrap gap-2 mb-3">
        <div>
            <h3 class="mb-1 fw-bold" style="color: #104c82;">
                <i class="fa-solid fa-folder-tree me-1"></i> Chuyên mục &amp; đồng bộ <code>post_count</code>
            </h3>
            <div class="small text-muted">
                Đối chiếu cột <code>categories.post_count</code> (Trigger <code>trg_posts_sync_category_count</code>) với Function <code>fn_count_posts_in_category</code>
            </div>
        </div>
        <span class="badge {{ $isSqlServer ? 'bg-success' : 'bg-warning text-dark' }} px-3 py-2">
            <i class="fa-solid fa-database me-1"></i> {{ $isSqlServer ? 'SQL Server Live' : 'SQLite tương thích' }}
        </span>
    </div>

    <div class="d-flex flex-wrap gap-2 mb-3">
        <a href="{{ route('admin.dashboard') }}" class="btn btn-outline-primary btn-sm">
            <i class="fa-solid fa-gauge-high me-1"></i> Tổng quan
        </a>
        <a href="{{ route('admin.posts.index') }}" class="btn btn-outline-primary btn-sm">
            <i class="fa-solid fa-file-lines me-1"></i> Quản lý bài viết
        </a>
        <a href="{{ route('admin.categories.index') }}" class="btn btn-primary btn-sm">
            <i class="fa-solid fa-folder-tree me-1"></i> Chuyên mục &amp; post_count
        </a>
        <a href="{{ route('admin.users.index') }}" class="btn btn-outline-secondary btn-sm">
            <i class="fa-solid fa-users me-1"></i> Quản lý người dùng
        </a>
    </div>

    <div class="card border-0 shadow-sm">
        <div class="table-responsive">
            <table class="table table-hover align-middle mb-0">
                <thead class="table-light">
                    <tr>
                        <th>ID</th>
                        <th>Tên chuyên mục</th>
                        <th>Mô tả</th>
                        <th class="text-center"><code>post_count</code> (Trigger)</th>
                        <th class="text-center"><code>fn_count_posts_in_category</code></th>
                        <th class="text-center">Đối chiếu</th>
                        <th>Cập nhật</th>
                        <th class="text-end">Thao tác</th>
                    </tr>
                </thead>
                <tbody>
                    @forelse ($categories as $cat)
                        <tr>
                            <td>#{{ $cat->id }}</td>
                            <td class="fw-semibold">{{ $cat->name }}</td>
                            <td class="small text-muted">{{ $cat->description }}</td>
                            <td class="text-center fs-5 fw-bold text-primary">{{ $cat->stored_post_count }}</td>
                            <td class="text-center fs-5 fw-semibold">{{ $cat->actual_post_count }}</td>
                            <td class="text-center">
                                @if ($cat->is_synced)
                                    <span class="badge bg-success">
                                        <i class="fa-solid fa-check me-1"></i> KHỚP
                                    </span>
                                @else
                                    <span class="badge bg-danger">
                                        <i class="fa-solid fa-triangle-exclamation me-1"></i> LỆCH
                                    </span>
                                @endif
                            </td>
                            <td class="small text-muted text-nowrap">{{ $cat->updated_at?->format('d/m/Y H:i') }}</td>
                            <td class="text-end">
                                <a href="{{ route('admin.posts.index', ['category' => $cat->id]) }}" class="btn btn-sm btn-outline-primary">
                                    Xem bài viết
                                </a>
                            </td>
                        </tr>
                    @empty
                        <tr>
                            <td colspan="8" class="text-center text-muted py-4">Chưa có chuyên mục nào.</td>
                        </tr>
                    @endforelse
                </tbody>
            </table>
        </div>
    </div>
@endsection
