import 'package:flutter/material.dart';

import '../../../data/models/models.dart';
import '../../../data/services/catalog_service.dart';
import '../../../widgets/common.dart';
import '../cart/cart_actions.dart';
import 'paged_products_view.dart';

/// [CHỨC NĂNG] Hiển thị sản phẩm theo danh mục (có phân trang).
class CategoryProductsScreen extends StatefulWidget {
  final Category category;
  const CategoryProductsScreen({super.key, required this.category});

  @override
  State<CategoryProductsScreen> createState() => _CategoryProductsScreenState();
}

class _CategoryProductsScreenState extends State<CategoryProductsScreen> {
  final _catalog = CatalogService();
  late Future<Paged<Product>> _future;
  int _page = 1;
  String _sort = 'newest';

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _future = _catalog.products(categoryId: widget.category.id, sort: _sort, page: _page, pageSize: 12);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.category.name),
        actions: [
          CartIconButton(onPressed: () => openCart(context)),
          const SizedBox(width: 8),
          const HomeButton(),
        ],
      ),
      body: PagedProductsView(
        future: _future,
        sort: _sort,
        onSortChanged: (s) => setState(() {
          _sort = s;
          _page = 1;
          _load();
        }),
        onPageChanged: (p) => setState(() {
          _page = p;
          _load();
        }),
        onRetry: () => setState(_load),
        emptyView: const EmptyView(icon: Icons.inventory_2_outlined, title: 'Danh mục chưa có sản phẩm'),
      ),
    );
  }
}
