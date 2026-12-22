@extends('layouts.app')

@section('title', 'Quản lý bài viết')

@section('content')
    <div class="d-flex justify-content-between align-items-start flex-wrap gap-2 mb-3">
        <div>
            <h3 class="mb-1 fw-bold" style="color: #104c82;">
                <i class="fa-solid fa-file-lines me-1"></i> Quản lý bài viết
            </h3>
            <div class="small text-muted">
                Tìm kiếm &amp; phân trang qua <code>sp_search_posts</code> &middot; Chuyển chuyên mục qua Transaction <code>sp_tx_transfer_post_category</code>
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
        <a href="{{ route('admin.posts.index') }}" class="btn btn-primary btn-sm">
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

    {{-- Bộ lọc tìm kiếm (sp_search_posts) --}}
    <div class="card border-0 shadow-sm mb-3">
        <div class="card-body">
            <form method="GET" action="{{ route('admin.posts.index') }}" class="row g-2 align-items-end">
                <div class="col-md-5">
                    <label class="form-label small fw-semibold mb-1">Từ khóa (tiêu đề / nội dung / tác giả)</label>
                    <input type="text" name="search" value="{{ $keyword }}" class="form-control form-control-sm" placeholder="Ví dụ: SQL, Trigger, ôn thi...">
                </div>
                <div class="col-md-3">
                    <label class="form-label small fw-semibold mb-1">Chuyên mục</label>
                    <select name="category" class="form-select form-select-sm">
                        <option value="">-- Tất cả chuyên mục --</option>
                        @foreach ($categories as $cat)
                            <option value="{{ $cat->id }}" @selected($categoryId === (int) $cat->id)>
                                {{ $cat->name }} ({{ $cat->post_count ?? 0 }})
                            </option>
                        @endforeach
                    </select>
                </div>
                <div class="col-md-2">
                    <label class="form-label small fw-semibold mb-1">Trạng thái</label>
                    <select name="status" class="form-select form-select-sm">
                        <option value="">-- Tất cả --</option>
                        <option value="active" @selected($status === 'active')>active</option>
                        <option value="locked" @selected($status === 'locked')>locked</option>
                        <option value="hidden" @selected($status === 'hidden')>hidden</option>
                    </select>
                </div>
                <div class="col-md-2 d-flex gap-1">
                    <button type="submit" class="btn btn-primary btn-sm flex-grow-1">
                        <i class="fa-solid fa-magnifying-glass"></i> Lọc
                    </button>
                    <a href="{{ route('admin.posts.index') }}" class="btn btn-outline-secondary btn-sm" title="Xóa bộ lọc">
                        <i class="fa-solid fa-rotate-left"></i>
                    </a>
                </div>
            </form>
        </div>
    </div>

    <div class="card border-0 shadow-sm">
        <div class="card-header bg-white d-flex justify-content-between align-items-center small">
            <span>Tìm thấy <strong>{{ $posts->total() }}</strong> bài viết</span>
            <span class="text-muted">Trang {{ $posts->currentPage() }} / {{ max(1, $posts->lastPage()) }}</span>
        </div>
        <div class="table-responsive">
            <table class="table table-hover align-middle mb-0">
                <thead class="table-light">
                    <tr>
                        <th>ID</th>
                        <th style="min-width: 240px;">Tiêu đề</th>
                        <th>Chuyên mục</th>
                        <th>Tác giả</th>
                        <th class="text-center">Bình luận</th>
                        <th class="text-center">Trạng thái</th>
                        <th>Ngày tạo</th>
                        <th class="text-end" style="min-width: 240px;">Hành động</th>
                    </tr>
                </thead>
                <tbody>
                    @forelse ($posts as $post)
                        <tr>
                            <td>#{{ $post->id }}</td>
                            <td>
                                <a href="{{ route('posts.show', $post->id) }}" class="text-decoration-none fw-semibold">
                                    {{ $post->title }}
                                </a>
                                <div class="small text-muted">{{ \Illuminate\Support\Str::limit($post->excerpt, 80) }}</div>
                            </td>
                            <td>
                                <span class="badge bg-primary-subtle text-primary border border-primary-subtle">
                                    {{ $post->category_name }}
                                </span>
                                <div class="small text-muted">post_count: <strong>{{ $post->category_post_count }}</strong></div>
                            </td>
                            <td>
                                <div>{{ $post->author_name }}</div>
                                <small class="text-muted">{{ $post->author_role }}</small>
                            </td>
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
                            <td class="small text-muted text-nowrap">{{ $post->created_at?->format('d/m/Y H:i') }}</td>
                            <td class="text-end text-nowrap">
                                <button
                                    type="button"
                                    class="btn btn-sm btn-outline-primary btn-transfer"
                                    data-bs-toggle="modal"
                                    data-bs-target="#transferCategoryModal"
                                    data-post-id="{{ $post->id }}"
                                    data-post-title="{{ $post->title }}"
                                    data-current-category-id="{{ $post->category_id ?? '' }}"
                                    data-current-category-name="{{ $post->category_name }}"
                                >
                                    <i class="fa-solid fa-right-left"></i> Chuyển CM
                                </button>
                                <form action="{{ route('admin.posts.toggle-lock', $post->id) }}"
                                      method="POST"
                                      class="d-inline">
                                    @csrf
                                    <button type="submit"
                                            class="btn btn-sm {{ ($post->status ?? 'active') === 'locked' ? 'btn-outline-success' : 'btn-outline-warning' }}"
                                            title="{{ ($post->status ?? 'active') === 'locked' ? 'Mở khóa bài viết' : 'Khóa bài viết (Trigger audit_logs)' }}">
                                        <i class="fa-solid {{ ($post->status ?? 'active') === 'locked' ? 'fa-lock-open' : 'fa-lock' }}"></i>
                                    </button>
                                </form>
                                <a href="{{ route('posts.show', $post->id) }}" class="btn btn-sm btn-outline-secondary" title="Xem bài viết">
                                    <i class="fa-solid fa-eye"></i>
                                </a>
                                <form action="{{ route('admin.posts.destroy', $post->id) }}"
                                      method="POST"
                                      class="d-inline"
                                      onsubmit="return confirm('Xóa bài viết #{{ $post->id }}?');">
                                    @csrf
                                    @method('DELETE')
                                    <button type="submit" class="btn btn-sm btn-outline-danger" title="Xóa bài viết">
                                        <i class="fa-solid fa-trash"></i>
                                    </button>
                                </form>
                            </td>
                        </tr>
                    @empty
                        <tr>
                            <td colspan="8" class="text-center text-muted py-4">Không tìm thấy bài viết phù hợp.</td>
                        </tr>
                    @endforelse
                </tbody>
            </table>
        </div>
        @if ($posts->hasPages())
            <div class="card-footer bg-white d-flex justify-content-center">
                {{ $posts->links() }}
            </div>
        @endif
    </div>

    {{-- Modal dùng chung: Chuyển chuyên mục (sp_tx_transfer_post_category) --}}
    <div class="modal fade" id="transferCategoryModal" tabindex="-1" aria-labelledby="transferModalLabel" aria-hidden="true">
        <div class="modal-dialog">
            <form id="transferCategoryForm" method="POST" action="" class="modal-content">
                @csrf
                <input type="hidden" name="search" value="{{ $keyword }}">
                <input type="hidden" name="category" value="{{ $categoryId }}">
                <input type="hidden" name="status" value="{{ $status }}">
                <input type="hidden" name="page" value="{{ $posts->currentPage() }}">

                <div class="modal-header">
                    <h5 class="modal-title" id="transferModalLabel">
                        <i class="fa-solid fa-right-left text-primary me-1"></i> Chuyển chuyên mục (Transaction)
                    </h5>
                    <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Đóng"></button>
                </div>

                <div class="modal-body">
                    <div class="p-2 bg-light rounded border mb-3 small">
                        <div><strong>Bài viết:</strong> <span id="modalPostTitle"></span></div>
                        <div><strong>Chuyên mục hiện tại:</strong> <span id="modalCurrentCategory" class="badge bg-secondary"></span></div>
                    </div>

                    <div class="mb-2 form-check form-switch">
                        <input class="form-check-input" type="checkbox" id="useCustomCategoryId">
                        <label class="form-check-label small" for="useCustomCategoryId">
                            Nhập ID chuyên mục thủ công (dùng demo nhập ID sai → <code>ROLLBACK</code>)
                        </label>
                    </div>

                    <div class="mb-3" id="selectCategoryGroup">
                        <label for="newCategorySelect" class="form-label fw-semibold">Chọn chuyên mục đích</label>
                        <select class="form-select" id="newCategorySelect" name="new_category_id" required>
                            <option value="">-- Chọn chuyên mục --</option>
                            @foreach ($categories as $cat)
                                <option value="{{ $cat->id }}">
                                    #{{ $cat->id }} - {{ $cat->name }} (hiện có {{ $cat->post_count ?? 0 }} bài)
                                </option>
                            @endforeach
                        </select>
                    </div>

                    <div class="mb-3 d-none" id="customCategoryGroup">
                        <label for="newCategoryInput" class="form-label fw-semibold">ID chuyên mục đích (ví dụ: 999999)</label>
                        <input type="number" class="form-control" id="newCategoryInput" placeholder="Nhập ID chuyên mục..." disabled>
                        <div class="form-text">Nếu ID không tồn tại hoặc trùng chuyên mục hiện tại, Transaction sẽ tự <code>ROLLBACK</code> sạch.</div>
                    </div>

                    <div class="mb-2">
                        <label for="transferNote" class="form-label fw-semibold">Ghi chú (lưu vào <code>audit_logs</code>)</label>
                        <input type="text" class="form-control" id="transferNote" name="note" maxlength="500" placeholder="Ví dụ: Đúng chủ đề hơn...">
                    </div>
                </div>

                <div class="modal-footer">
                    <button type="button" class="btn btn-outline-secondary" data-bs-dismiss="modal">Hủy</button>
                    <button type="submit" class="btn btn-primary">
                        <i class="fa-solid fa-check me-1"></i> Thực hiện chuyển
                    </button>
                </div>
            </form>
        </div>
    </div>

    <script>
        (function () {
            const form = document.getElementById('transferCategoryForm');
            const titleEl = document.getElementById('modalPostTitle');
            const currentCatEl = document.getElementById('modalCurrentCategory');
            const toggle = document.getElementById('useCustomCategoryId');
            const selectGroup = document.getElementById('selectCategoryGroup');
            const customGroup = document.getElementById('customCategoryGroup');
            const selectEl = document.getElementById('newCategorySelect');
            const inputEl = document.getElementById('newCategoryInput');
            const routeTemplate = @json(route('admin.posts.transfer', ['post' => '__POST_ID__']));

            function syncInputMode() {
                if (toggle.checked) {
                    selectGroup.classList.add('d-none');
                    customGroup.classList.remove('d-none');
                    selectEl.disabled = true;
                    selectEl.removeAttribute('name');
                    inputEl.disabled = false;
                    inputEl.setAttribute('name', 'new_category_id');
                    inputEl.required = true;
                } else {
                    customGroup.classList.add('d-none');
                    selectGroup.classList.remove('d-none');
                    inputEl.disabled = true;
                    inputEl.removeAttribute('name');
                    inputEl.required = false;
                    selectEl.disabled = false;
                    selectEl.setAttribute('name', 'new_category_id');
                    selectEl.required = true;
                }
            }

            toggle.addEventListener('change', syncInputMode);

            document.querySelectorAll('.btn-transfer').forEach(btn => {
                btn.addEventListener('click', () => {
                    const postId = btn.dataset.postId;
                    form.action = routeTemplate.replace('__POST_ID__', postId);
                    titleEl.textContent = `#${postId} - ${btn.dataset.postTitle}`;
                    currentCatEl.textContent = btn.dataset.currentCategoryName;
                    selectEl.value = '';
                    inputEl.value = '';
                    toggle.checked = false;
                    syncInputMode();
                });
            });
        })();
    </script>
@endsection
