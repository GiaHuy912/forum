@extends('layouts.app')

@section('title', $post->title)

@section('content')
    <div style="margin-bottom: 16px;">
        <a href="{{ route('posts.index') }}" class="btn btn-outline">← Quay lại danh sách bài viết</a>
    </div>

    <article class="card">
        <div class="post-detail-header">
            <h1 class="page-title">{{ $post->title }}</h1>
            <div class="post-meta">
                <span>Tác giả: <strong>{{ $post->user->name ?? 'Ẩn danh' }}</strong></span>
                <span>•</span>
                <span>Chuyên mục: <strong>{{ $post->category->name ?? 'Chưa phân loại' }}</strong></span>
                <span>•</span>
                <span>Đăng lúc {{ $post->created_at?->format('d/m/Y H:i') }}</span>
            </div>
        </div>

        <div class="post-detail-content">{!! nl2br(e($post->content)) !!}</div>

        @auth
            @canany(['update', 'delete'], $post)
                <div class="post-actions">
                    @can('update', $post)
                        <a href="{{ route('posts.edit', $post) }}" class="btn btn-outline">Chỉnh sửa bài viết</a>
                    @endcan

                    @can('delete', $post)
                        <form action="{{ route('posts.destroy', $post) }}" method="POST" onsubmit="return confirm('Bạn có chắc chắn muốn xóa bài viết này không?');">
                            @csrf
                            @method('DELETE')
                            <button type="submit" class="btn btn-danger">Xóa bài viết</button>
                        </form>
                    @endcan
                </div>
            @endcanany
        @endauth
    </article>

    <section class="card">
        <div class="card-header" style="margin-bottom: 14px;">
            <div>
                <h2 class="section-title">Bình luận ({{ $post->comment_count }})</h2>
                <p class="section-subtitle">Tính cả các câu trả lời lồng nhau.</p>
            </div>
            @if (auth()->user()?->isAdmin())
                <span @class(['badge', 'text-bg-success' => $post->comment_count == $actualCount, 'text-bg-warning' => $post->comment_count != $actualCount])>
                    comment_count: {{ $post->comment_count }} · Thực tế: {{ $actualCount }}
                </span>
            @endif
        </div>

        @error('parent_id')
            <p class="alert alert-danger mx-3" role="alert">{{ $message }}</p>
        @enderror
        @if (! $canComment)
            <p class="alert alert-warning mx-3" role="status">
                {{ $post->status === 'locked' ? 'Bài viết đã khóa.' : 'Bài viết đã ẩn.' }} Không thể thêm hoặc sửa bình luận.
            </p>
        @elseif (auth()->check())
            <form action="{{ route('comments.store', $post) }}" method="POST" style="margin-bottom: 24px;">
                @csrf
                <div class="form-group">
                    <label for="content" class="form-label">Viết bình luận của bạn</label>
                    <textarea
                        id="content"
                        name="content"
                        aria-describedby="comment-limits"
                        rows="3"
                        minlength="2" maxlength="2000" required
                        @class(['form-control', 'is-invalid' => $errors->has('content') && !old('parent_id') && !old('editing_id')])
                        placeholder="Chia sẻ góc nhìn của bạn..."
                    >{{ !old('parent_id') && !old('editing_id') && is_string(old('content')) ? old('content') : '' }}</textarea>
                    <p id="comment-limits" class="form-text mb-0">Tối đa 5 bình luận trong 60 giây trên toàn diễn đàn, kể cả trả lời. Đợi 30 giây để gửi lại cùng nội dung ở cùng vị trí.</p>
                    @if (!old('parent_id') && !old('editing_id'))
                        @error('content')
                            <span class="error-text">{{ $message }}</span>
                        @enderror
                    @endif
                </div>
                <button type="submit" class="btn btn-primary">Đăng bình luận</button>
            </form>
        @else
            <div class="empty-state" style="padding: 18px; margin-bottom: 20px;">
                Vui lòng <a href="{{ route('login') }}" style="color: #1a73e8; font-weight: 600;">đăng nhập</a> để tham gia bình luận.
            </div>
        @endif

        @php($rootComments = $commentsByParent->get('', collect()))

        @if ($rootComments->isEmpty())
            <div class="empty-state">
                Chưa có bình luận nào cho bài viết này.
            </div>
        @else
            <div class="comment-list">
                @foreach ($rootComments as $comment)
                    @include('posts.partials.comment', ['comment' => $comment, 'depth' => 0])
                @endforeach
            </div>
        @endif
    </section>

    <script>
        function toggleReplyForm(commentId) {
            const form = document.getElementById('reply-form-' + commentId);
            if (form) {
                form.style.display = (form.style.display === 'none' || form.style.display === '') ? 'block' : 'none';
            }
        }

        function toggleEditForm(commentId) {
            const contentDiv = document.getElementById('comment-content-' + commentId);
            const editForm = document.getElementById('edit-form-' + commentId);
            const actionsDiv = document.getElementById('comment-actions-' + commentId);

            if (!contentDiv || !editForm) return;

            if (editForm.style.display === 'none' || editForm.style.display === '') {
                editForm.style.display = 'block';
                contentDiv.style.display = 'none';
                if (actionsDiv) actionsDiv.style.display = 'none';
            } else {
                editForm.style.display = 'none';
                contentDiv.style.display = 'block';
                if (actionsDiv) actionsDiv.style.display = 'flex';
            }
        }
    </script>
@endsection