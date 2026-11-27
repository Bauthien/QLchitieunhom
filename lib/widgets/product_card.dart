import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/utils/formatters.dart';
import '../data/models/models.dart';
import 'app_image.dart';

/// Thẻ sản phẩm trong lưới (trang chủ, danh mục, tìm kiếm, liên quan).
class ProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback onTap;
  final VoidCallback? onAddToCart;

  const ProductCard({super.key, required this.product, required this.onTap, this.onAddToCart});

  @override
  Widget build(BuildContext context) {
    final p = product;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(children: [
                Positioned.fill(child: AppImage(url: p.imageUrl, seed: p.name, icon: productIcon(p.name, p.categoryName))),
                if (!p.inStock)
                  Positioned.fill(
                    child: Container(
                      color: Colors.black38,
                      alignment: Alignment.center,
                      child: const Text('HẾT HÀNG', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    ),
                  ),
                if (DateTime.now().difference(p.createdAt).inDays < 3 && p.inStock)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(8)),
                      child: const Text('MỚI', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.categoryName.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, letterSpacing: 0.6, color: AppColors.primaryDark, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: 38,
                    child: Text(p.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, height: 1.35)),
                  ),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(
                      child: Text(Fmt.money(p.price),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.w800, fontSize: 15)),
                    ),
                    if (onAddToCart != null)
                      SizedBox(
                        width: 34,
                        height: 34,
                        child: IconButton.filled(
                          tooltip: 'Thêm vào giỏ',
                          padding: EdgeInsets.zero,
                          style: IconButton.styleFrom(
                            backgroundColor: p.inStock ? AppColors.primary : AppColors.border,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: p.inStock ? onAddToCart : null,
                          icon: const Icon(Icons.add_shopping_cart_rounded, size: 18, color: Colors.white),
                        ),
                      ),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lưới sản phẩm responsive (2 cột trên điện thoại, nhiều cột trên web).
class ProductGrid extends StatelessWidget {
  final List<Product> products;
  final void Function(Product) onTap;
  final void Function(Product)? onAddToCart;
  final bool shrinkWrap;

  const ProductGrid({super.key, required this.products, required this.onTap, this.onAddToCart, this.shrinkWrap = true});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 230,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.66,
      ),
      itemCount: products.length,
      itemBuilder: (_, i) => ProductCard(
        product: products[i],
        onTap: () => onTap(products[i]),
        onAddToCart: onAddToCart == null ? null : () => onAddToCart!(products[i]),
      ),
    );
  }
}
