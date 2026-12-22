<?php

namespace App\Http\Controllers;

use App\Models\Post;
use App\Services\CommentDatabaseService;
use App\Services\PostDatabaseService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Gate;
use Illuminate\View\View;

class PostController extends Controller
{
    private const MESSAGES = [
        'title.required' => 'Vui lòng nhập tiêu đề bài viết.',
        'title.max' => 'Tiêu đề không được vượt quá 255 ký tự.',
        'content.required' => 'Vui lòng nhập nội dung bài viết.',
        'content.min' => 'Nội dung bài viết phải có ít nhất 10 ký tự.',
        'content.max' => 'Nội dung không được vượt quá 10000 ký tự.',
        'category_id.required' => 'Vui lòng chọn chuyên mục.',
        'category_id.exists' => 'Chuyên mục không hợp lệ.',
    ];

    private const RULES = [
        'category_id' => 'required|exists:categories,id',
        'title' => 'required|string|max:255',
        'content' => 'required|string|min:10|max:10000',
    ];

    public function index(Request $request)
    {
        $search = trim((string) $request->input('search'));
        $categoryId = $request->filled('category') && ctype_digit((string) $request->input('category'))
            ? (int) $request->input('category')
            : null;

        $posts = Post::with(['user', 'category'])
            ->withCount('comments')
            ->when($search !== '', fn ($q) => $q->where('title', 'like', "%{$search}%"))
            ->when($categoryId !== null, fn ($q) => $q->where('category_id', $categoryId))
            ->latest()
            ->paginate(10)
            ->withQueryString();

        return view('posts.index', compact('posts', 'search'));
    }

    public function create()
    {
        return view('posts.create');
    }

    public function store(Request $request, PostDatabaseService $postService)
    {
        $validated = $request->validate(self::RULES, self::MESSAGES);

        $post = Post::create($validated + ['user_id' => Auth::id()]);
        $postService->syncCategoryPostCountsOnFallback([$post->category_id]);

        return redirect()->route('posts.show', $post)
            ->with('success', 'Đăng bài viết thành công!');
    }

    public function show(Post $post, CommentDatabaseService $comments): View
    {
        $post->load(['user', 'category']);

        return view('posts.show', [
            'post' => $post,
            'canComment' => $post->status === 'active',
            ...$comments->thread($post),
        ]);
    }

    public function edit(Post $post)
    {
        Gate::authorize('update', $post);

        return view('posts.edit', compact('post'));
    }

    public function update(Request $request, Post $post, PostDatabaseService $postService)
    {
        Gate::authorize('update', $post);

        $oldCategoryId = $post->category_id ? (int) $post->category_id : null;
        $post->update($request->validate(self::RULES, self::MESSAGES));
        $postService->syncCategoryPostCountsOnFallback([$oldCategoryId, $post->category_id]);

        return redirect()->route('posts.show', $post)
            ->with('success', 'Cập nhật bài viết thành công!');
    }

    public function destroy(Post $post, PostDatabaseService $postService)
    {
        Gate::authorize('delete', $post);

        $oldCategoryId = $post->category_id ? (int) $post->category_id : null;
        $post->delete();
        $postService->syncCategoryPostCountsOnFallback([$oldCategoryId]);

        return redirect()->route('posts.index')
            ->with('success', 'Đã xóa bài viết thành công!');
    }
}
