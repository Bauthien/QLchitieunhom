import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../providers/cart_provider.dart';
import '../../../widgets/common.dart';
import 'cart_screen.dart';

/// [CHỨC NĂNG] Thêm sản phẩm vào giỏ hàng (dùng ở nút "Thêm giỏ" khắp app).
Future<bool> addToCart(BuildContext context, Product p, {int quantity = 1}) async {
  try {
    await context.read<CartProvider>().add(p.id, quantity: quantity);
    if (!context.mounted) return true;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        backgroundColor: AppColors.navy,
        content: Row(children: [
          const Icon(Icons.check_circle_rounded, color: AppColors.success),
          const SizedBox(width: 10),
          Expanded(child: Text('Đã thêm "${p.name}" vào giỏ', maxLines: 2, overflow: TextOverflow.ellipsis)),
        ]),
        action: SnackBarAction(
          label: 'XEM GIỎ',
          textColor: AppColors.primaryLight,
          onPressed: () => openCart(context),
        ),
      ));
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, e.toString(), error: true);
    return false;
  }
}

void openCart(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const CartScreen(standalone: true)));
