<?php

namespace App\Http\Controllers;

use App\Models\Comment;
use App\Models\Post;
use App\Services\CommentDatabaseService;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;
use Illuminate\View\View;

class CommentController extends Controller
{
    private const CONTENT = ['required', 'string', 'min:2', 'max:2000'];

    private const MESSAGES = [
        'content.required' => 'Nội dung bình luận không được để trống.',
        'content.string' => 'Nội dung bình luận phải là văn bản.',
        'content.min' => 'Bình luận phải có ít nhất :min ký tự.',
        'content.max' => 'Bình luận không được vượt quá :max ký tự.',
        'parent_id.integer' => 'Bình luận cha không hợp lệ.',
        'parent_id.between' => 'Bình luận cha không hợp lệ.',
    ];

    public function __construct(private CommentDatabaseService $comments) {}

    public function store(Request $request, Post $post): RedirectResponse
    {
        $data = $request->validate([
            'content' => self::CONTENT,
            'parent_id' => ['bail', 'nullable', 'integer', 'between:1,2147483647'],
        ], self::MESSAGES);

        $this->comments->add($post, $request->user()->id, $data['content'], $data['parent_id'] ?? null);

        return redirect()->route('posts.show', $post)->with('success', 'Đã đăng bình luận thành công!');
    }

    public function edit(Comment $comment): View
    {
        Gate::authorize('update', $comment);
        abort_unless($comment->post->status === 'active', 403, 'Bài viết không cho phép sửa bình luận.');

        return view('comments.edit', compact('comment'));
    }

    public function update(Request $request, Comment $comment): RedirectResponse
    {
        Gate::authorize('update', $comment);
        $data = $request->validate(['content' => self::CONTENT], self::MESSAGES);
        $this->comments->update($comment, $request->user()->id, $data['content']);

        return redirect()->route('posts.show', $comment->post_id)->with('success', 'Đã cập nhật bình luận!');
    }

    public function destroy(Request $request, Comment $comment): RedirectResponse
    {
        Gate::authorize('delete', $comment);
        $removed = $this->comments->deleteTree($comment, $request->user()->id);

        return redirect()->route('posts.show', $comment->post_id)
            ->with('success', $removed > 1 ? "Đã xóa cả nhánh gồm {$removed} bình luận." : 'Đã xóa bình luận.');
    }
}
