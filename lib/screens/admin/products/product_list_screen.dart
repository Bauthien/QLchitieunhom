import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/services/catalog_service.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/common.dart';
import '../../../widgets/pagination_bar.dart';
import 'product_form_screen.dart';

/// [ADMIN] Quản lý sản phẩm theo từng danh mục: hiển thị có phân trang, thêm, sửa, xóa.
class ProductListScreen extends StatefulWidget {
  const ProductListScreen({super.key});

  @override
  State<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends State<ProductListScreen> {
  final _service = CatalogService();
  final _search = TextEditingController();
  late Future<Paged<Product>> _future;
  late Future<List<Category>> _categories;
  int? _categoryId;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _categories = _service.categories();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _load() => _future = _service.products(categoryId: _categoryId, search: _search.text.trim(), page: _page, pageSize: 10);

  void _reload({bool resetPage = false}) => setState(() {
    if (resetPage) _page = 1;
    _categories = _service.categories();
    _load();
  });

  Future<void> _openForm([Product? p]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ProductFormScreen(product: p, defaultCategoryId: _categoryId),
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _delete(Product p) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa sản phẩm',
      message: 'Xóa "${p.name}"? Hình ảnh sản phẩm cũng sẽ bị xóa.',
      confirmText: 'Xóa',
      danger: true,
    );
    if (!ok || !mounted) return;
    // Server kiểm tra sản phẩm đã có trong đơn hàng hay chưa
    if (await runAction(context, () => _service.deleteProduct(p.id), success: 'Đã xóa sản phẩm')) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: const Text('Quản lý sản phẩm'), automaticallyImplyLeading: false),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm sản phẩm'),
      ),
      body: ResponsiveCenter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: 360,
                    child: TextField(
                      controller: _search,
                      onSubmitted: (_) => _reload(resetPage: true),
                      decoration: InputDecoration(
                        hintText: 'Tìm sản phẩm...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward_rounded), onPressed: () => _reload(resetPage: true)),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 260,
                    child: FutureBuilder<List<Category>>(
                      future: _categories,
                      builder: (context, snap) => DropdownButtonFormField<int?>(
                        initialValue: _categoryId,
                        isExpanded: true,
                        decoration: const InputDecoration(prefixIcon: Icon(Icons.filter_list_rounded)),
                        items: [
                          const DropdownMenuItem(value: null, child: Text('Tất cả danh mục')),
                          for (final c in snap.data ?? <Category>[])
                            DropdownMenuItem(
                              value: c.id,
                              child: Text('${c.name} (${c.productCount})', overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) {
                          _categoryId = v;
                          _reload(resetPage: true);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<Paged<Product>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
                  if (!snap.hasData) return const LoadingView();
                  final data = snap.data!;
                  if (data.items.isEmpty) return const EmptyView(icon: Icons.inventory_2_outlined, title: 'Không có sản phẩm');
                  return RefreshIndicator(
                    onRefresh: () async => _reload(),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                      children: [
                        for (final p in data.items) ...[
                          _ProductRow(product: p, onEdit: () => _openForm(p), onDelete: () => _delete(p)),
                          const SizedBox(height: 10),
                        ],
                        PaginationBar(
                          page: data.page,
                          totalPages: data.totalPages,
                          totalItems: data.totalItems,
                          onPageChanged: (pg) => setState(() {
                            _page = pg;
                            _load();
                          }),
                        ),
                      ],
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

class _ProductRow extends StatelessWidget {
  final Product product;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _ProductRow({required this.product, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final p = product;
    final stockColor = p.stock == 0 ? AppColors.danger : (p.stock <= 5 ? AppColors.warning : AppColors.success);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              AppImage(
                url: p.imageUrl,
                seed: p.name,
                icon: productIcon(p.name, p.categoryName),
                width: 70,
                height: 70,
                radius: BorderRadius.circular(12),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Pill(text: p.categoryName, color: AppColors.primaryDark),
                        Pill(text: 'Kho: ${p.stock} ${p.unit}', color: stockColor),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      Fmt.money(p.price),
                      style: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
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
        ),
      ),
    );
  }
}
