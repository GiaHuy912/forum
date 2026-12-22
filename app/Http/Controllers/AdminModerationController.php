<?php

namespace App\Http\Controllers;

use App\Models\Post;
use App\Services\ModerationAnalyticsService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use RuntimeException;

class AdminModerationController extends Controller
{
    public function statistics(Request $request, ModerationAnalyticsService $service)
    {
        $months = max(1, min(24, (int) $request->input('months', 6)));
        $analytics = $service->getDashboardAnalytics($months);
        $ranking = $service->getUserActivityRanking();
        $isSqlServer = $service->isSqlServer();
        $driverLabel = $service->getDriverLabel();

        return view('adminPage.statistics', compact(
            'analytics',
            'ranking',
            'months',
            'isSqlServer',
            'driverLabel'
        ));
    }

    public function reports(Request $request, ModerationAnalyticsService $service)
    {
        $status = $request->filled('status') ? (string) $request->input('status') : null;
        $reports = $service->getReports($status);
        $isSqlServer = $service->isSqlServer();
        $driverLabel = $service->getDriverLabel();

        return view('adminPage.reports', compact(
            'reports',
            'status',
            'isSqlServer',
            'driverLabel'
        ));
    }

    public function resolveReport(Request $request, ModerationAnalyticsService $service)
    {
        $validated = $request->validate([
            'report_id' => ['required', 'integer'],
            'decision' => ['required', 'in:resolved,rejected'],
            'penalty' => ['nullable', 'integer', 'min:0', 'max:100'],
            'note' => ['nullable', 'string', 'max:500'],
        ], [
            'report_id.required' => 'Vui lòng nhập hoặc chọn ID báo cáo.',
            'report_id.integer' => 'ID báo cáo phải là số nguyên.',
        ]);

        try {
            $result = $service->resolveReport(
                (int) $validated['report_id'],
                Auth::id(),
                $validated['decision'],
                (int) ($validated['penalty'] ?? 10),
                $validated['note'] ?? null
            );

            return redirect()
                ->route('admin.reports.index', $request->only('status'))
                ->with('success', $result['message']);
        } catch (RuntimeException $e) {
            return redirect()
                ->route('admin.reports.index', $request->only('status'))
                ->with('error', $e->getMessage());
        }
    }

    public function togglePostLock(Request $request, Post $post, ModerationAnalyticsService $service)
    {
        try {
            $result = $service->togglePostLock((int) $post->id, Auth::id());

            return redirect()
                ->back()
                ->with('success', $result['message']);
        } catch (RuntimeException $e) {
            return redirect()
                ->back()
                ->with('error', $e->getMessage());
        }
    }

    public function lockOldPosts(Request $request, ModerationAnalyticsService $service)
    {
        $validated = $request->validate([
            'days_old' => ['required', 'integer', 'min:1', 'max:3650'],
        ]);

        try {
            $result = $service->lockOldPosts((int) $validated['days_old'], Auth::id());

            return redirect()
                ->route('admin.statistics.index')
                ->with('success', $result['message']);
        } catch (RuntimeException $e) {
            return redirect()
                ->route('admin.statistics.index')
                ->with('error', $e->getMessage());
        }
    }

    public function auditLogs(ModerationAnalyticsService $service)
    {
        $logs = $service->getAuditLogs(40);
        $isSqlServer = $service->isSqlServer();
        $driverLabel = $service->getDriverLabel();

        return view('adminPage.audit_logs', compact('logs', 'isSqlServer', 'driverLabel'));
    }
}
