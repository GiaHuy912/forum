<?php

namespace App\Http\Controllers;

use App\Services\PostDatabaseService;

class AdminDashboardController extends Controller
{
    public function index(PostDatabaseService $postService)
    {
        return view('adminPage.dashboard', $postService->getDashboardData());
    }
}
