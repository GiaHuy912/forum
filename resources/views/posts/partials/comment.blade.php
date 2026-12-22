@php
    $author = $comment->author_name ?? $comment->user->name ?? 'Ẩn danh';
    $replies = $commentsByParent->get($comment->id);
    $editing = $canComment && is_numeric(old('editing_id')) && (int) old('editing_id') === (int) $comment->id;
    $replying = is_numeric(old('parent_id')) && (int) old('parent_id') === (int) $comment->id;
    $draft = is_string(old('content')) ? old('content') : '';
@endphp
<div @class(['comment-item' => ! $depth, 'border-top py-2' => $depth]) id="comment-{{ $comment->id }}">
    <div class="comment-meta">
        <strong>{{ $author }}</strong>
        @if ($depth)
            <a class="text-secondary text-decoration-none" href="#comment-{{ $comment->parent_id }}">↳ {{ $parentAuthor }}</a>
        @endif
        <span>·</span>
        <span>{{ $comment->created_at?->format('d/m/Y H:i') }}</span>
    </div>

    <div id="comment-content-{{ $comment->id }}" class="comment-content" @style(['display: none' => $editing])>{{ $comment->content }}</div>

    @auth
        @if ($canComment && auth()->user()->can('update', $comment))
            <form id="edit-form-{{ $comment->id }}" action="{{ route('comments.update', $comment) }}" method="POST" class="my-2" style="display: {{ $editing ? 'block' : 'none' }};">
                @csrf
                @method('PUT')
                <input type="hidden" name="editing_id" value="{{ $comment->id }}">
                <textarea name="content" aria-label="Sửa bình luận" rows="2" class="form-control mb-2" minlength="2" maxlength="2000" required>{{ $editing ? $draft : $comment->content }}</textarea>
                @if ($editing)
                    @error('content') <span class="error-text">{{ $message }}</span> @enderror
                @endif
                <button type="submit" class="btn btn-primary btn-sm">Lưu lại</button>
                <button type="button" onclick="toggleEditForm({{ $comment->id }})" class="btn btn-outline btn-sm">Hủy</button>
            </form>
        @endif

        <div id="comment-actions-{{ $comment->id }}" class="comment-actions gap-3 align-items-center" @style(['display: none' => $editing])>
            @if ($canComment)
                <button type="button" onclick="toggleReplyForm({{ $comment->id }})" class="btn btn-link btn-sm p-0 text-decoration-none">Trả lời</button>
                @can('update', $comment)
                    <button type="button" onclick="toggleEditForm({{ $comment->id }})" class="btn btn-link btn-sm p-0 text-decoration-none">Sửa</button>
                @endcan
            @endif
            @can('delete', $comment)
                <form action="{{ route('comments.destroy', $comment) }}" method="POST" onsubmit="return confirm('{{ $replies ? 'Xóa bình luận này và tất cả câu trả lời bên dưới?' : 'Xóa bình luận này?' }}');">
                    @csrf
                    @method('DELETE')
                    <button type="submit" class="btn btn-link btn-sm p-0 text-danger text-decoration-none">{{ $replies ? 'Xóa cả nhánh' : 'Xóa' }}</button>
                </form>
            @endcan
        </div>

        @if ($canComment)
            <form id="reply-form-{{ $comment->id }}" action="{{ route('comments.store', $post) }}" method="POST" class="mt-2 ps-3 border-start" style="display: {{ $replying ? 'block' : 'none' }};">
                @csrf
                <input type="hidden" name="parent_id" value="{{ $comment->id }}">
                <textarea name="content" rows="2" class="form-control mb-2" aria-describedby="comment-limits" aria-label="Trả lời {{ $author }}" placeholder="Trả lời {{ $author }}..." minlength="2" maxlength="2000" required>{{ $replying ? $draft : '' }}</textarea>
                @if ($replying)
                    @error('content') <span class="error-text">{{ $message }}</span> @enderror
                @endif
                <button type="submit" class="btn btn-primary btn-sm">Gửi trả lời</button>
                <button type="button" onclick="toggleReplyForm({{ $comment->id }})" class="btn btn-outline btn-sm">Hủy</button>
            </form>
        @endif
    @endauth

    @if ($replies)
        <div @class(['mt-2', 'ms-2 ps-3 border-start border-2' => $depth < 3])>
            @foreach ($replies as $reply)
                @include('posts.partials.comment', ['comment' => $reply, 'depth' => $depth + 1, 'parentAuthor' => $author])
            @endforeach
        </div>
    @endif
</div>
