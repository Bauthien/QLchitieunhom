import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/local/local_db.dart';
import '../../../data/models/models.dart';
import '../../../data/services/catalog_service.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/common.dart';
import '../../../widgets/pagination_bar.dart';
import '../../../widgets/product_card.dart';
import '../cart/cart_actions.dart';

/// [CHỨC NĂNG] Chi tiết sản phẩm + nút thêm giỏ hàng + sản phẩm liên quan (có phân trang).
class ProductDetailScreen extends StatefulWidget {
  final int productId;
  const ProductDetailScreen({super.key, required this.productId});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  final _catalog = CatalogService();
  late Future<Product> _future;
  late Future<Paged<Product>> _related;
  int _relatedPage = 1;
  int _qty = 1;
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    _future = _loadProduct();
    _related = _catalog.related(widget.productId, page: 1);
  }

  /// Tải sản phẩm từ API, rồi ghi vào SQLite (bảng recent_products) để hiện ở mục "Đã xem gần đây".
  Future<Product> _loadProduct() async {
    try {
      final p = await _catalog.product(widget.productId);
      LocalDb.instance.addRecentProduct(p).catchError((_) {});
      return p;
    } on ApiException catch (e) {
      if (e.statusCode == 404) LocalDb.instance.removeRecentProduct(widget.productId).catchError((_) {});
      rethrow;
    }
  }

  Future<void> _add(Product p, {bool buyNow = false}) async {
    setState(() => _adding = true);
    final ok = await addToCart(context, p, quantity: _qty);
    if (!mounted) return;
    setState(() => _adding = false);
    if (ok && buyNow) openCart(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết sản phẩm'),
        actions: [
          CartIconButton(onPressed: () => openCart(context)),
          const SizedBox(width: 8),
          const HomeButton(),
        ],
      ),
      body: FutureBuilder<Product>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorView(error: snap.error!, onRetry: () => setState(() => _future = _loadProduct()));
          }
          if (!snap.hasData) return const LoadingView();
          final p = snap.data!;
          final wide = isWide(context);
          final image = AspectRatio(
            aspectRatio: 1,
            child: AppImage(url: p.imageUrl, seed: p.name, icon: productIcon(p.name, p.categoryName), radius: BorderRadius.circular(20)),
          );
          final info = _info(p);

          return ResponsiveCenter(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: image),
                      const SizedBox(width: 28),
                      Expanded(child: info),
                    ],
                  )
                else ...[
                  image,
                  const SizedBox(height: 16),
                  info,
                ],
                SectionTitle('Sản phẩm liên quan'),
                _relatedSection(),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _info(Product p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Pill(text: p.categoryName, color: AppColors.primaryDark, icon: categoryIcon(p.categoryName)),
        const SizedBox(height: 10),
        Text(
          p.name,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: AppColors.navy),
        ),
        const SizedBox(height: 10),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: Fmt.money(p.price),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.accent),
              ),
              TextSpan(
                text: '  / ${p.unit}',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        p.inStock
            ? Pill(text: 'Còn hàng: ${p.stock} ${p.unit}', color: AppColors.success, icon: Icons.inventory_2_rounded)
            : const Pill(text: 'Hết hàng', color: AppColors.danger, icon: Icons.remove_shopping_cart_rounded),
        const SizedBox(height: 18),
        Text(
          'Mô tả',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy),
        ),
        const SizedBox(height: 6),
        Text(
          p.description?.isNotEmpty == true ? p.description! : 'Chưa có mô tả.',
          style: TextStyle(color: AppColors.textSecondary, height: 1.5),
        ),
        const SizedBox(height: 20),
        if (p.inStock) ...[
          Row(
            children: [
              const Text('Số lượng', style: TextStyle(fontWeight: FontWeight.w600)),
              const Spacer(),
              QuantityStepper(value: _qty, max: p.stock, onChanged: (v) => setState(() => _qty = v)),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _adding ? null : () => _add(p),
                  icon: const Icon(Icons.add_shopping_cart_rounded),
                  label: const Text('Thêm vào giỏ'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
                  onPressed: _adding ? null : () => _add(p, buyNow: true),
                  icon: const Icon(Icons.flash_on_rounded),
                  label: const Text('Mua ngay'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _relatedSection() {
    return FutureBuilder<Paged<Product>>(
      future: _related,
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox(height: 120, child: LoadingView());
        final data = snap.data!;
        if (data.items.isEmpty) return Text('Không có sản phẩm liên quan', style: TextStyle(color: AppColors.textSecondary));
        return Column(
          children: [
            ProductGrid(
              products: data.items,
              onTap: (p) => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: p.id))),
              onAddToCart: (p) => addToCart(context, p),
            ),
            PaginationBar(
              page: data.page,
              totalPages: data.totalPages,
              onPageChanged: (pg) => setState(() {
                _relatedPage = pg;
                _related = _catalog.related(widget.productId, page: _relatedPage);
              }),
            ),
          ],
        );
      },
    );
  }
}

/// Nút tăng/giảm số lượng.
class QuantityStepper extends StatelessWidget {
  final int value;
  final int max;
  final ValueChanged<int> onChanged;
  final bool compact;
  const QuantityStepper({super.key, required this.value, required this.max, required this.onChanged, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final size = compact ? 30.0 : 38.0;
    Widget btn(IconData icon, VoidCallback? onTap) => SizedBox(
      width: size,
      height: size,
      child: IconButton(padding: EdgeInsets.zero, iconSize: compact ? 16 : 20, onPressed: onTap, icon: Icon(icon), color: AppColors.navy),
    );
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(Icons.remove_rounded, value > 1 ? () => onChanged(value - 1) : null),
          SizedBox(
            width: compact ? 28 : 40,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          btn(Icons.add_rounded, value < max ? () => onChanged(value + 1) : null),
        ],
      ),
    );
  }
}
