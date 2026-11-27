import 'package:flutter/material.dart';

import '../core/config/api_config.dart';
import '../core/theme/app_colors.dart';

/// Ảnh từ server. Nếu chưa có ảnh -> hiển thị ô màu gradient + icon (đẹp hơn ảnh lỗi).
class AppImage extends StatelessWidget {
  final String? url;
  final String? seed; // dùng để chọn màu cho ảnh giữ chỗ
  final IconData icon;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? radius;

  const AppImage({
    super.key,
    required this.url,
    this.seed,
    this.icon = Icons.shopping_bag_rounded,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.radius,
  });

  @override
  Widget build(BuildContext context) {
    final full = ApiConfig.imageUrl(url);
    final child = full == null
        ? _placeholder()
        : Image.network(
            full,
            width: width,
            height: height,
            fit: fit,
            errorBuilder: (_, _, _) => _placeholder(),
            loadingBuilder: (c, w, p) => p == null ? w : _placeholder(loading: true),
          );
    return ClipRRect(borderRadius: radius ?? BorderRadius.zero, child: child);
  }

  Widget _placeholder({bool loading = false}) {
    final color = AppColors.palette[(seed ?? '').hashCode.abs() % AppColors.palette.length];
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.18), color.withValues(alpha: 0.38)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: loading
          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
          : LayoutBuilder(
              builder: (_, c) => Icon(icon, color: color, size: (c.maxHeight.isFinite ? c.maxHeight : 80) * 0.38),
            ),
    );
  }
}

/// Icon minh họa cho sản phẩm (khi chưa có ảnh) dựa theo từ khóa trong tên.
IconData productIcon(String name, [String category = '']) {
  final n = name.toLowerCase();
  const map = <String, IconData>{
    'gạo': Icons.rice_bowl_rounded,
    'mì': Icons.ramen_dining_rounded,
    'trứng': Icons.egg_alt_rounded,
    'dầu': Icons.opacity_rounded,
    'mắm': Icons.soup_kitchen_rounded,
    'thịt': Icons.set_meal_rounded,
    'nước suối': Icons.water_drop_rounded,
    'bình nước': Icons.water_drop_rounded,
    'cà phê': Icons.coffee_rounded,
    'trà': Icons.emoji_food_beverage_rounded,
    'sữa': Icons.local_drink_rounded,
    'giấy vệ sinh': Icons.layers_rounded,
    'giặt': Icons.local_laundry_service_rounded,
    'rửa chén': Icons.wash_rounded,
    'rác': Icons.delete_rounded,
    'chổi': Icons.cleaning_services_rounded,
    'vở': Icons.menu_book_rounded,
    'bút': Icons.edit_rounded,
    'giấy in': Icons.print_rounded,
    'bìa': Icons.folder_rounded,
    'ổ cắm': Icons.power_rounded,
    'đèn': Icons.lightbulb_rounded,
    'cáp': Icons.cable_rounded,
    'chuột': Icons.mouse_rounded,
    'router': Icons.router_rounded,
    'phim': Icons.movie_rounded,
    'xe': Icons.directions_bus_rounded,
    'internet': Icons.wifi_rounded,
    'dọn': Icons.cleaning_services_rounded,
    'bóng': Icons.sports_soccer_rounded,
  };
  for (final e in map.entries) {
    if (n.contains(e.key)) return e.value;
  }
  return categoryIcon(category);
}

/// Icon minh họa cho danh mục dựa theo tên.
IconData categoryIcon(String name) {
  final n = name.toLowerCase();
  if (n.contains('thực phẩm') || n.contains('đồ ăn')) return Icons.rice_bowl_rounded;
  if (n.contains('uống')) return Icons.local_cafe_rounded;
  if (n.contains('sinh hoạt') || n.contains('gia dụng')) return Icons.cleaning_services_rounded;
  if (n.contains('văn phòng') || n.contains('học')) return Icons.edit_note_rounded;
  if (n.contains('điện')) return Icons.devices_other_rounded;
  if (n.contains('dịch vụ') || n.contains('vé')) return Icons.confirmation_number_rounded;
  return Icons.category_rounded;
}
