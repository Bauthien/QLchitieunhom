import 'package:flutter/material.dart';

/// Bảng màu của ứng dụng.
/// Chủ đạo: xanh da trời. Phụ: xanh navy (chữ/tiêu đề), cam san hô (giá, nút mua).
class AppColors {
  /// Chế độ tối đang bật hay không (ThemeProvider đặt giá trị này rồi vẽ lại cả app).
  /// Các màu nền / chữ bên dưới đổi theo chế độ, màu thương hiệu giữ nguyên.
  static bool isDark = false;

  // Xanh da trời - màu chủ đạo
  static const primary = Color(0xFF0EA5E9);
  static const primaryDark = Color(0xFF0284C7);
  static const primaryLight = Color(0xFF7DD3FC);
  static Color get primarySoft => isDark ? const Color(0xFF0C2A40) : const Color(0xFFE0F2FE);

  // Xanh navy - tiêu đề, chữ đậm
  static Color get navy => isDark ? const Color(0xFFBAE6FD) : const Color(0xFF0C4A6E);

  // Cam san hô - giá tiền, nút kêu gọi hành động
  static const accent = Color(0xFFF97316);
  static Color get accentSoft => isDark ? const Color(0xFF3B2412) : const Color(0xFFFFEDD5);

  // Trạng thái
  static const success = Color(0xFF10B981);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFEF4444);
  static const purple = Color(0xFF8B5CF6);

  // Nền & chữ
  static Color get background => isDark ? const Color(0xFF0B1220) : const Color(0xFFF4F8FB);
  static Color get surface => isDark ? const Color(0xFF131C2E) : Colors.white;
  static Color get border => isDark ? const Color(0xFF26324A) : const Color(0xFFE2E8F0);
  static Color get textPrimary => isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
  static Color get textSecondary => isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
  static Color get textHint => isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8);

  static const primaryGradient = LinearGradient(
    colors: [Color(0xFF38BDF8), Color(0xFF0284C7)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const headerGradient = LinearGradient(
    colors: [Color(0xFF0EA5E9), Color(0xFF0C4A6E)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Màu cho biểu đồ / ảnh giữ chỗ theo thứ tự.
  static const palette = [
    Color(0xFF0EA5E9),
    Color(0xFFF97316),
    Color(0xFF10B981),
    Color(0xFF8B5CF6),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF14B8A6),
  ];
}
