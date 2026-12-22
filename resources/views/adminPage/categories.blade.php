@extends('layouts.app')

@section('title', 'Quản lý chuyên mục')
@push('styles')
    <link rel="stylesheet" href="{{ asset('css/admin-categories.css') }}">
@endpush

@section('content')
<div class="category-page">
    <nav class="cat-nav" aria-label="Quản trị">
        <a href="{{ route('admin.dashboard') }}"><i class="fa-solid fa-gauge-high"></i> Tổng quan</a>
        <a href="{{ route('admin.posts.index') }}"><i class="fa-solid fa-file-lines"></i> Bài viết</a>
        <a href="{{ route('admin.categories.index') }}" aria-current="page"><i class="fa-solid fa-folder-tree"></i> Chuyên mục</a>
        <a href="{{ route('admin.users.index') }}"><i class="fa-solid fa-user-group"></i> Người dùng</a>
        <a href="{{ route('admin.statistics.index') }}"><i class="fa-solid fa-chart-column"></i> Thống kê</a>
        <a href="{{ route('admin.reports.index') }}"><i class="fa-solid fa-flag"></i> Báo cáo</a>
        <a href="{{ route('admin.audit-logs.index') }}"><i class="fa-solid fa-clock-rotate-left"></i> Nhật ký</a>
    </nav>

    <div class="cat-heading">
        <h1>Quản lý chuyên mục</h1>
        <span class="cat-db"><i class="fa-solid fa-database"></i>
            {{ match ($driver) { 'sqlsrv' => 'SQL Server', 'sqlite' => 'SQLite · Cục bộ', default => strtoupper($driver) } }}
        </span>
        <button class="btn btn-primary" type="button" data-open="cat-create">
            <i class="fa-solid fa-plus"></i> Thêm chuyên mục
        </button>
    </div>
    @if ($errors->has('target_id'))
        <div class="alert alert-danger" role="alert">{{ $errors->first('target_id') }}</div>
    @endif

    <dl class="cat-metrics">
        @foreach ([
            ['folder-open', 'Chuyên mục', $categories->count()],
            ['file-lines', 'Bài viết', $categories->sum('total_posts')],
            ['comments', 'Bình luận', $categories->sum('total_comments')],
            ['lock', 'Bài bị khóa', $categories->sum('locked_posts')],
        ] as [$icon, $label, $value])
            <div>
                <dt><i class="fa-solid fa-{{ $icon }} cat-icon"></i>{{ $label }}</dt>
                <dd>{{ number_format($value, 0, ',', '.') }}</dd>
            </div>
        @endforeach
    </dl>

    <section class="cat-panel" aria-label="Danh sách chuyên mục">
        <table class="cat-table">
            <thead>
                <tr>
                    <th scope="col">Chuyên mục</th>
                    <th scope="col">Bài viết</th>
                    <th scope="col">Bình luận</th>
                    <th scope="col" title="Số bình luận trung bình trên mỗi bài viết">TB/bài</th>
                    <th scope="col">Bài khóa</th>
                    <th scope="col">Bài mới nhất</th>
                    <th scope="col">Thao tác</th>
                </tr>
            </thead>
            <tbody>
                @forelse ($categories as $cat)
                    @php
                        $id = $cat->category_id;
                        $name = $cat->category_name;
                        $icon = match ($name) {
                            'Học tập' => 'graduation-cap',
                            'Đời sống sinh viên' => 'users',
                            'Công nghệ' => 'laptop-code',
                            'Việc làm & Thực tập' => 'briefcase',
                            'Giải trí' => 'gamepad',
                            default => 'folder',
                        };
                    @endphp
                    <tr data-category="{{ $id }}" data-name="{{ $name }}" data-count="{{ $cat->total_posts }}">
                        <th scope="row">
                            <div class="cat-title">
                                <i class="fa-solid fa-{{ $icon }} cat-icon"></i>
                                <div>
                                    <a href="{{ route('admin.posts.index', ['category' => $id]) }}" title="Xem bài viết của {{ $name }}">{{ $name }}</a>
                                    <small title="{{ $cat->description }}">{{ $cat->description ?: 'Chưa có mô tả' }}</small>
                                </div>
                            </div>
                        </th>
                        <td data-label="Bài viết">{{ $cat->total_posts }}</td>
                        <td data-label="Bình luận">{{ $cat->total_comments }}</td>
                        <td data-label="BL/bài">{{ number_format((float) $cat->comment_rate, 2, ',', '.') }}</td>
                        <td data-label="Bài khóa">
                            @if ($cat->locked_posts)
                                <span class="cat-locked"><i class="fa-solid fa-lock"></i> {{ $cat->locked_posts }}</span>
                            @else
                                <span class="text-secondary">0</span>
                            @endif
                        </td>
                        <td class="cat-latest">
                            @if ($cat->latest_post_id)
                                <a href="{{ route('posts.show', $cat->latest_post_id) }}" title="{{ $cat->latest_post_title }}">{{ $cat->latest_post_title }}</a>
                                @if ($cat->latest_post_at)
                                    <small>{{ \Carbon\Carbon::parse($cat->latest_post_at)->format('d/m/Y · H:i') }}</small>
                                @endif
                            @else
                                <span class="text-secondary">Chưa có bài viết</span>
                            @endif
                        </td>
                        <td class="cat-actions">
                            <button type="button" data-open="cat-merge" data-url="{{ route('admin.categories.merge', $id) }}"
                                aria-label="Gộp {{ $name }}" @disabled($categories->count() < 2)>
                                <i class="fa-solid fa-code-merge"></i> Gộp
                            </button>
                            <button type="button" data-open="cat-delete" data-url="{{ route('admin.categories.destroy', $id) }}"
                                aria-label="Xóa {{ $name }}" title="Xóa {{ $name }}">
                                <i class="fa-regular fa-trash-can"></i><span class="visually-hidden">Xóa</span>
                            </button>
                        </td>
                    </tr>
                @empty
                    <tr><td class="cat-empty" colspan="7">Chưa có chuyên mục. Chọn “Thêm chuyên mục” để bắt đầu.</td></tr>
                @endforelse
            </tbody>
        </table>
        <div class="cat-note">Chọn tên chuyên mục để xem bài viết. TB/bài là số bình luận trung bình trên mỗi bài.</div>
    </section>

    <details class="cat-panel cat-check" @if($mismatches) open @endif>
        <summary>
            <i class="fa-solid fa-chevron-right"></i> Đối chiếu số bài viết
            <span class="{{ $mismatches ? 'text-danger' : 'text-success' }}">
                {{ $mismatches ? $mismatches.' mục bị lệch' : $categories->count().'/'.$categories->count().' khớp' }}
            </span>
        </summary>
        <p class="cat-note">So sánh <code>categories.post_count</code> với
            @if ($driver === 'sqlsrv') <code>dbo.fn_count_posts_in_category</code> @else số bài thực tế trong bảng <code>posts</code> @endif
        </p>
        @foreach ($categories as $cat)
            <div class="cat-check-row">
                <span>#{{ $cat->category_id }} · {{ $cat->category_name }}</span>
                <span>Đã lưu <b>{{ $cat->stored_count }}</b></span>
                <span>Thực tế <b>{{ $cat->actual_count }}</b></span>
                @if ((int) $cat->stored_count === (int) $cat->actual_count)
                    <strong class="text-success">KHỚP</strong>
                @else
                    <strong class="text-danger">LỆCH</strong>
                @endif
                <time>{{ $cat->updated_at ? \Carbon\Carbon::parse($cat->updated_at)->format('d/m/Y H:i') : '' }}</time>
            </div>
        @endforeach
    </details>

    <section class="cat-panel cat-history">
        <h2><i class="fa-solid fa-clock-rotate-left"></i> Nhật ký chuyên mục</h2>
        @forelse ($logs as $log)
            @php
                $old = json_decode($log->old_value ?? '', true);
                $new = json_decode($log->new_value ?? '', true);
            @endphp
            <div class="cat-log">
                @if ($log->action === 'MERGE_CATEGORIES')
                    <span class="cat-tag">Gộp</span>
                    <span>{{ $old['name'] ?? '#'.$log->target_id }} → {{ $new['name'] ?? 'Chuyên mục đích' }} · {{ $new['moved_posts'] ?? 0 }} bài</span>
                @else
                    <span class="cat-tag cat-deleted">Xóa</span>
                    <span>{{ $old['name'] ?? '#'.$log->target_id }} · Chuyên mục rỗng</span>
                @endif
                <small>{{ $log->user?->name ?? 'Hệ thống' }}</small>
                <time>{{ $log->created_at?->format('d/m/Y · H:i') }}</time>
            </div>
        @empty
            <p class="cat-note">Chưa có thao tác xóa hoặc gộp chuyên mục.</p>
        @endforelse
    </section>

    <dialog id="cat-create" aria-labelledby="cat-create-title" @if ($errors->hasAny(['name', 'description'])) data-invalid @endif>
        <form method="post" action="{{ route('admin.categories.store') }}">
            @csrf
            <h2 id="cat-create-title">Thêm chuyên mục</h2>
            <label for="cat-name">Tên chuyên mục</label>
            <input class="form-control" id="cat-name" name="name" required maxlength="150" autofocus
                   placeholder="Ví dụ, Học bổng" value="{{ is_string(old('name')) ? old('name') : '' }}">
            @error('name') <small class="text-danger">{{ $message }}</small> @enderror
            <label for="cat-description">Mô tả <span class="text-secondary">(tùy chọn)</span></label>
            <textarea class="form-control" name="description" id="cat-description" maxlength="500" rows="3">{{ is_string(old('description')) ? old('description') : '' }}</textarea>
            @error('description') <small class="text-danger">{{ $message }}</small> @enderror
            <footer>
                <button type="button" data-close class="btn btn-light">Hủy</button>
                <button type="submit" class="btn btn-primary">Tạo chuyên mục</button>
            </footer>
        </form>
    </dialog>

    <dialog id="cat-merge" aria-labelledby="cat-merge-title">
        <form method="post">
            @csrf
            <h2 id="cat-merge-title">Gộp chuyên mục</h2>
            <p>Chuyển toàn bộ <strong data-count></strong> bài của <strong data-source></strong> sang chuyên mục đích. Bình luận đi theo bài viết.</p>
            <label for="cat-target">Chuyên mục đích</label>
            <select class="form-select" name="target_id" id="cat-target" required>
                <option value="">Chọn chuyên mục đích</option>
                @foreach ($categories as $cat)
                    <option value="{{ $cat->category_id }}">{{ $cat->category_name }} ({{ $cat->total_posts }} bài)</option>
                @endforeach
            </select>
            <p class="cat-warning">Sau khi gộp, chuyên mục nguồn sẽ bị xóa. Thao tác này không thể hoàn tác trên web.</p>
            <footer>
                <button type="button" data-close class="btn btn-light">Hủy</button>
                <button type="submit" class="btn btn-primary">Xác nhận gộp</button>
            </footer>
        </form>
    </dialog>

    <dialog id="cat-delete" aria-labelledby="cat-delete-title">
        <form method="post">
            @csrf
            @method('DELETE')
            <h2 id="cat-delete-title">Xóa chuyên mục?</h2>
            <p>Chuyên mục <strong data-source></strong> hiện có <strong data-count></strong> bài viết.</p>
            <p class="cat-warning">Chỉ chuyên mục rỗng mới được xóa. Nếu còn bài, hệ thống sẽ chặn yêu cầu và giữ nguyên dữ liệu.</p>
            <footer>
                <button type="button" data-close class="btn btn-light" autofocus>Hủy</button>
                <button type="submit" class="btn btn-danger">Xác nhận xóa</button>
            </footer>
        </form>
    </dialog>
</div>
<script>
    const categoryPage = document.querySelector('.category-page');
    categoryPage.querySelector('dialog[data-invalid]')?.showModal();
    categoryPage.querySelectorAll('button[data-close]').forEach(button => {
        button.addEventListener('click', () => button.closest('dialog').close());
    });
    categoryPage.querySelectorAll('button[data-open]').forEach(button => {
        button.addEventListener('click', () => {
            const modal = document.getElementById(button.dataset.open);
            const row = button.closest('tr');
            if (row) {
                modal.querySelector('form').action = button.dataset.url;
                modal.querySelector('[data-source]').textContent = row.dataset.name;
                modal.querySelector('[data-count]').textContent = row.dataset.count;
                const target = modal.querySelector('select');
                if (target) {
                    target.value = '';
                    for (const option of target.options) {
                        option.hidden = option.disabled = option.value === row.dataset.category;
                    }
                }
            }
            modal.showModal();
        });
    });
</script>
@endsection
