<?php

use App\Http\Controllers\AdminCategoryController;
use App\Http\Controllers\AdminDashboardController;
use App\Http\Controllers\AdminModerationController;
use App\Http\Controllers\AdminPostController;
use App\Http\Controllers\AdminUserController;
use App\Http\Controllers\CommentController;
use App\Http\Controllers\PostController;
use Illuminate\Support\Facades\Route;

Route::redirect('/', '/posts');

Route::resource('posts', PostController::class)
    ->except(['index', 'show'])
    ->middleware('auth');

Route::resource('posts', PostController::class)
    ->only(['index', 'show']);

Route::prefix('admin')
    ->name('admin.')
    ->middleware(['auth', 'admin'])
    ->group(function () {
        Route::get('/', [AdminDashboardController::class, 'index'])
            ->name('dashboard');

        Route::get('/categories', [AdminCategoryController::class, 'index'])
            ->name('categories.index');
        Route::post('/categories', [AdminCategoryController::class, 'store'])
            ->name('categories.store');
        Route::delete('/categories/{category}', [AdminCategoryController::class, 'destroy'])
            ->whereNumber('category')->name('categories.destroy');
        Route::post('/categories/{category}/merge', [AdminCategoryController::class, 'merge'])
            ->whereNumber('category')->name('categories.merge');

        Route::get('/posts', [AdminPostController::class, 'index'])
            ->name('posts.index');

        Route::post('/posts/{post}/transfer-category', [AdminPostController::class, 'transferCategory'])
            ->name('posts.transfer');

        Route::delete('/posts/{post}', [AdminPostController::class, 'destroy'])
            ->name('posts.destroy');

        Route::get('/users', [AdminUserController::class, 'index'])
            ->name('users.index');

        Route::delete('/users/{user}', [AdminUserController::class, 'destroy'])
            ->name('users.destroy');

        Route::get('/statistics', [AdminModerationController::class, 'statistics'])
            ->name('statistics.index');

        Route::get('/reports', [AdminModerationController::class, 'reports'])
            ->name('reports.index');

        Route::post('/reports/resolve', [AdminModerationController::class, 'resolveReport'])
            ->name('reports.resolve');

        Route::post('/posts/{post}/toggle-lock', [AdminModerationController::class, 'togglePostLock'])
            ->name('posts.toggle-lock');

        Route::post('/posts/lock-old', [AdminModerationController::class, 'lockOldPosts'])
            ->name('posts.lock-old');

        Route::get('/audit-logs', [AdminModerationController::class, 'auditLogs'])
            ->name('audit-logs.index');
    });

Route::middleware('auth')->group(function () {
    Route::post('/posts/{post}/comments', [CommentController::class, 'store'])
        ->name('comments.store');

    Route::resource('comments', CommentController::class)
        ->only(['edit', 'update', 'destroy']);
});

require __DIR__.'/auth.php';
