import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../widgets/common.dart';
import '../../../widgets/pagination_bar.dart';
import '../../../widgets/product_card.dart';
import '../cart/cart_actions.dart';
import 'product_detail_screen.dart';

/// Lưới sản phẩm + phân trang + sắp xếp, dùng chung cho
/// "Sản phẩm theo danh mục" và "Tìm kiếm sản phẩm".
class PagedProductsView extends StatelessWidget {
  final Future<Paged<Product>>? future;
  final String sort;
  final ValueChanged<String> onSortChanged;
  final ValueChanged<int> onPageChanged;
  final VoidCallback onRetry;
  final Widget? emptyView;

  const PagedProductsView({
    super.key,
    required this.future,
    required this.sort,
    required this.onSortChanged,
    required this.onPageChanged,
    required this.onRetry,
    this.emptyView,
  });

  static const sorts = {
    'newest': 'Mới nhất',
    'price_asc': 'Giá tăng dần',
    'price_desc': 'Giá giảm dần',
    'name': 'Tên A-Z',
  };

  @override
  Widget build(BuildContext context) {
    if (future == null) return emptyView ?? const SizedBox.shrink();
    return FutureBuilder<Paged<Product>>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) return ErrorView(error: snap.error!, onRetry: onRetry);
        if (!snap.hasData) return const LoadingView();
        final data = snap.data!;
        if (data.items.isEmpty) {
          return emptyView ??
              const EmptyView(icon: Icons.search_off_rounded, title: 'Không tìm thấy sản phẩm', message: 'Hãy thử từ khóa hoặc danh mục khác');
        }
        return ResponsiveCenter(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              Expanded(
                child: Text('${data.totalItems} sản phẩm', style: const TextStyle(color: AppColors.textSecondary)),
              ),
              PopupMenuButton<String>(
                initialValue: sort,
                onSelected: onSortChanged,
                itemBuilder: (_) => [for (final e in sorts.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
                child: Row(children: [
                  const Icon(Icons.sort_rounded, size: 20, color: AppColors.primaryDark),
                  const SizedBox(width: 4),
                  Text(sorts[sort]!, style: const TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w600)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            ProductGrid(
              products: data.items,
              onTap: (p) => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: p.id))),
              onAddToCart: (p) => addToCart(context, p),
            ),
            PaginationBar(page: data.page, totalPages: data.totalPages, onPageChanged: onPageChanged),
          ]),
        );
      },
    );
  }
}
