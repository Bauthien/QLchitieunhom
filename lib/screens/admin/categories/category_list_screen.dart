import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../data/services/catalog_service.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/common.dart';
import 'category_form_screen.dart';

/// [ADMIN] Quản lý danh mục: hiển thị, thêm, sửa, xóa (kiểm tra còn sản phẩm trước khi xóa).
class CategoryListScreen extends StatefulWidget {
  const CategoryListScreen({super.key});

  @override
  State<CategoryListScreen> createState() => _CategoryListScreenState();
}

class _CategoryListScreenState extends State<CategoryListScreen> {
  final _service = CatalogService();
  final _search = TextEditingController();
  late Future<List<Category>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _load() => _future = _service.categories(search: _search.text.trim());

  Future<void> _openForm([Category? c]) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CategoryFormScreen(category: c)));
    if (saved == true) setState(_load);
  }

  Future<void> _delete(Category c) async {
    // Kiểm tra phía app trước cho thân thiện, server cũng kiểm tra lại.
    if (c.productCount > 0) {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.block_rounded, color: AppColors.danger, size: 40),
          title: const Text('Không thể xóa danh mục'),
          content: Text(
            'Danh mục "${c.name}" đang có ${c.productCount} sản phẩm.\n'
            'Hãy xóa hoặc chuyển các sản phẩm sang danh mục khác trước khi xóa.',
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đã hiểu'))],
        ),
      );
      return;
    }
    final ok = await confirmDialog(
      context,
      title: 'Xóa danh mục',
      message: 'Xóa danh mục "${c.name}"? Ảnh của danh mục cũng sẽ bị xóa.',
      confirmText: 'Xóa',
      danger: true,
    );
    if (!ok || !mounted) return;
    if (await runAction(context, () => _service.deleteCategory(c.id), success: 'Đã xóa danh mục')) setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: const Text('Quản lý danh mục'), automaticallyImplyLeading: false),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm danh mục'),
      ),
      body: ResponsiveCenter(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _search,
                onSubmitted: (_) => setState(_load),
                onChanged: (v) {
                  if (v.isEmpty) setState(_load);
                },
                decoration: InputDecoration(
                  hintText: 'Tìm danh mục...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward_rounded), onPressed: () => setState(_load)),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Category>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => setState(_load));
                  if (!snap.hasData) return const LoadingView();
                  final list = snap.data!;
                  if (list.isEmpty) return const EmptyView(icon: Icons.category_outlined, title: 'Chưa có danh mục');
                  return RefreshIndicator(
                    onRefresh: () async => setState(_load),
                    child: GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 360,
                        mainAxisExtent: 112,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                      ),
                      itemCount: list.length,
                      itemBuilder: (_, i) =>
                          _CategoryCard(category: list[i], onEdit: () => _openForm(list[i]), onDelete: () => _delete(list[i])),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final Category category;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _CategoryCard({required this.category, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final c = category;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              AppImage(url: c.imageUrl, seed: c.name, icon: categoryIcon(c.name), width: 84, height: 84, radius: BorderRadius.circular(14)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      c.description ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Pill(text: '${c.productCount} sản phẩm', color: AppColors.primaryDark, icon: Icons.inventory_2_outlined),
                  ],
                ),
              ),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Sửa',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, color: AppColors.primaryDark),
                  ),
                  IconButton(
                    tooltip: 'Xóa',
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
