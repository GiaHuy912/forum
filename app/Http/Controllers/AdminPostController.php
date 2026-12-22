<?php

namespace App\Http\Controllers;

use App\Models\Category;
use App\Models\Post;
use App\Services\PostDatabaseService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Gate;
use RuntimeException;

class AdminPostController extends Controller
{
    public function index(Request $request, PostDatabaseService $postService)
    {
        $keyword = trim((string) $request->input('search', ''));
        $categoryId = $request->filled('category') && ctype_digit((string) $request->input('category'))
            ? (int) $request->input('category')
            : null;
        $status = $request->filled('status') ? (string) $request->input('status') : null;
        $page = max(1, (int) $request->input('page', 1));

        $posts = $postService->searchPosts($keyword, $categoryId, $status, $page, 10);
        $categories = Category::orderBy('id')->get();
        $isSqlServer = $postService->isSqlServer();
        $driverLabel = $postService->getDriverLabel();

        return view('adminPage.admin', compact(
            'posts',
            'categories',
            'keyword',
            'categoryId',
            'status',
            'isSqlServer',
            'driverLabel'
        ));
    }

    public function transferCategory(Request $request, Post $post, PostDatabaseService $postService)
    {
        $validated = $request->validate([
            'new_category_id' => ['required', 'integer'],
            'note' => ['nullable', 'string', 'max:500'],
        ], [
            'new_category_id.required' => 'Vui lòng nhập hoặc chọn ID chuyên mục đích.',
            'new_category_id.integer' => 'ID chuyên mục đích phải là số nguyên.',
            'note.max' => 'Ghi chú không được vượt quá 500 ký tự.',
        ]);

        try {
            $result = $postService->transferPostCategory(
                (int) $post->id,
                (int) $validated['new_category_id'],
                Auth::id(),
                $validated['note'] ?? null
            );

            $flash = "Đã chuyển bài #{$result['post_id']} từ \"{$result['old_category_name']}\" (còn {$result['old_category_post_count']} bài) sang \"{$result['new_category_name']}\" (tăng lên {$result['new_category_post_count']} bài) và ghi nhật ký audit_logs.";

            return redirect()
                ->route('admin.posts.index', $request->only(['search', 'category', 'status', 'page']))
                ->with('success', $flash);
        } catch (RuntimeException $e) {
            return redirect()
                ->route('admin.posts.index', $request->only(['search', 'category', 'status', 'page']))
                ->with('error', $e->getMessage());
        }
    }

    public function destroy(Post $post, PostDatabaseService $postService)
    {
        Gate::authorize('delete', $post);

        $oldCategoryId = $post->category_id ? (int) $post->category_id : null;
        $post->delete();
        $postService->syncCategoryPostCountsOnFallback([$oldCategoryId]);

        return redirect()->route('admin.posts.index')
            ->with('success', 'Đã xóa bài viết.');
    }
}
