<?php

namespace App\Http\Controllers;

use App\Models\AuditLog;
use App\Services\CategoryDatabaseService;
use DomainException;
use Illuminate\Database\QueryException;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\View\View;

class AdminCategoryController extends Controller
{
    public function __construct(private CategoryDatabaseService $categories) {}

    public function index(): View
    {
        $categories = $this->categories->statistics();
        $mismatches = $categories->filter(fn ($item) => (int) $item->stored_count !== (int) $item->actual_count)->count();
        $driver = DB::getDriverName();
        $logs = AuditLog::with('user:id,name')
            ->where('target_table', 'categories')
            ->whereIn('action', ['MERGE_CATEGORIES', 'DELETE_CATEGORY'])
            ->latest('id')->limit(5)->get();

        return view('adminPage.categories', compact('categories', 'driver', 'logs', 'mismatches'));
    }

    public function store(Request $request): RedirectResponse
    {
        $data = $request->validate([
            'name' => ['required', 'string', 'max:150'],
            'description' => ['nullable', 'string', 'max:500'],
        ], [
            'name.required' => 'Vui lòng nhập tên chuyên mục.',
            'name.string' => 'Tên chuyên mục không hợp lệ.',
            'name.max' => 'Tên chuyên mục tối đa 150 ký tự.',
            'description.string' => 'Mô tả không hợp lệ.',
            'description.max' => 'Mô tả tối đa 500 ký tự.',
        ]);

        return $this->run(
            fn () => $this->categories->create($data['name'], $data['description'] ?? null),
            'Đã tạo chuyên mục “'.$data['name'].'”.'
        );
    }

    public function destroy(Request $request, int $category): RedirectResponse
    {
        return $this->run(
            fn () => $this->categories->delete($category, $request->user()->id),
            'Đã xóa chuyên mục rỗng và ghi nhật ký.'
        );
    }

    public function merge(Request $request, int $category): RedirectResponse
    {
        $data = $request->validate([
            'target_id' => ['required', 'integer', 'between:1,2147483647'],
        ], ['target_id.*' => 'Vui lòng chọn chuyên mục đích hợp lệ.']);

        return $this->run(
            fn () => $this->categories->merge($category, (int) $data['target_id'], $request->user()->id),
            'Đã gộp chuyên mục, chuyển toàn bộ bài viết và ghi nhật ký.'
        );
    }

    private function run(callable $operation, string $success): RedirectResponse
    {
        $redirect = to_route('admin.categories.index');
        try {
            $operation();

            return $redirect->with('success', $success);
        } catch (DomainException $error) {
            return $redirect->with('error', $error->getMessage());
        } catch (QueryException $error) {
            report($error);

            return $redirect->with('error', 'Thao tác không hoàn tất. Hãy kiểm tra kết nối và nhật ký Laravel.');
        }
    }
}
