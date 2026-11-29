import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../providers/cart_provider.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/common.dart';
import '../catalog/product_detail_screen.dart';
import '../member_shell.dart';
import 'checkout_screen.dart';

/// [CHỨC NĂNG] Hiển thị giỏ hàng, cập nhật số lượng, xóa sản phẩm, chuyển sang đặt hàng.
class CartScreen extends StatelessWidget {
  /// true khi mở bằng Navigator.push (có nút back), false khi là 1 tab.
  final bool standalone;
  const CartScreen({super.key, this.standalone = false});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CartProvider>();
    final cart = provider.cart;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: standalone,
        title: Text('Giỏ hàng${cart.totalQuantity > 0 ? ' (${cart.totalQuantity})' : ''}'),
        actions: [
          if (cart.items.isNotEmpty)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              onPressed: () async {
                final ok = await confirmDialog(
                  context,
                  title: 'Xóa giỏ hàng',
                  message: 'Xóa tất cả sản phẩm trong giỏ?',
                  confirmText: 'Xóa hết',
                  danger: true,
                );
                if (ok && context.mounted) await runAction(context, provider.clear, success: 'Đã xóa giỏ hàng');
              },
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('Xóa hết'),
            ),
          const HomeButton(),
        ],
      ),
      body: provider.loading && cart.items.isEmpty
          ? const LoadingView()
          : cart.items.isEmpty
          ? EmptyView(
              icon: Icons.shopping_cart_outlined,
              title: 'Giỏ hàng đang trống',
              message: 'Hãy chọn vài món đồ cho nhóm của bạn nhé!',
              action: FilledButton.icon(
                onPressed: () {
                  if (standalone) Navigator.pop(context);
                  MemberShell.goToTab(context, MemberShell.tabHome);
                },
                icon: const Icon(Icons.storefront_rounded),
                label: const Text('Mua sắm ngay'),
              ),
            )
          : RefreshIndicator(
              onRefresh: provider.load,
              child: ResponsiveCenter(
                maxWidth: 860,
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  itemCount: cart.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _CartItemTile(item: cart.items[i]),
                ),
              ),
            ),
      bottomNavigationBar: cart.items.isEmpty ? null : _Summary(cart: cart),
    );
  }
}

class _CartItemTile extends StatelessWidget {
  final CartItem item;
  const _CartItemTile({required this.item});

  @override
  Widget build(BuildContext context) {
    final provider = context.read<CartProvider>();
    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(color: AppColors.danger, borderRadius: BorderRadius.circular(16)),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      confirmDismiss: (_) =>
          confirmDialog(context, title: 'Xóa sản phẩm', message: 'Xóa "${item.productName}" khỏi giỏ?', confirmText: 'Xóa', danger: true),
      onDismissed: (_) => runAction(context, () => provider.remove(item.id)),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: item.productId))),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                AppImage(
                  url: item.imageUrl,
                  seed: item.productName,
                  icon: productIcon(item.productName),
                  width: 76,
                  height: 76,
                  radius: BorderRadius.circular(12),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.productName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text('${Fmt.money(item.price)} / ${item.unit}', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          QuantityStepper(
                            compact: true,
                            value: item.quantity,
                            max: item.stock,
                            onChanged: (v) => runAction(context, () => provider.updateQuantity(item.id, v)),
                          ),
                          const Spacer(),
                          Text(
                            Fmt.money(item.lineTotal),
                            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.accent),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Xóa',
                  icon: Icon(Icons.close_rounded, color: AppColors.textHint),
                  onPressed: () async {
                    final ok = await confirmDialog(
                      context,
                      title: 'Xóa sản phẩm',
                      message: 'Xóa "${item.productName}" khỏi giỏ?',
                      confirmText: 'Xóa',
                      danger: true,
                    );
                    if (ok && context.mounted) await runAction(context, () => provider.remove(item.id), success: 'Đã xóa khỏi giỏ');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final Cart cart;
  const _Summary({required this.cart});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, -4))],
      ),
      child: SafeArea(
        child: ResponsiveCenter(
          maxWidth: 860,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tổng (${cart.totalQuantity} sản phẩm)', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                      Text(
                        Fmt.money(cart.totalAmount),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.accent),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.accent, padding: const EdgeInsets.symmetric(horizontal: 24)),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CheckoutScreen())),
                  icon: const Icon(Icons.shopping_bag_rounded),
                  label: const Text('Đặt hàng'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
