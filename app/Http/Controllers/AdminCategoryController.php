<?php

namespace App\Http\Controllers;

use App\Services\PostDatabaseService;

class AdminCategoryController extends Controller
{
    public function index(PostDatabaseService $postService)
    {
        $categories = $postService->getCategoryCounts();
        $isSqlServer = $postService->isSqlServer();
        $driverLabel = $postService->getDriverLabel();

        return view('adminPage.categories', compact('categories', 'isSqlServer', 'driverLabel'));
    }
}
