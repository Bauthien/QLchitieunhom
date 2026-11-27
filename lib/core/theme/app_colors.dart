import 'package:flutter/material.dart';

/// Bảng màu của ứng dụng.
/// Chủ đạo: xanh da trời. Phụ: xanh navy (chữ/tiêu đề), cam san hô (giá, nút mua).
class AppColors {
  // Xanh da trời - màu chủ đạo
  static const primary = Color(0xFF0EA5E9);
  static const primaryDark = Color(0xFF0284C7);
  static const primaryLight = Color(0xFF7DD3FC);
  static const primarySoft = Color(0xFFE0F2FE);

  // Xanh navy - tiêu đề, chữ đậm
  static const navy = Color(0xFF0C4A6E);

  // Cam san hô - giá tiền, nút kêu gọi hành động
  static const accent = Color(0xFFF97316);
  static const accentSoft = Color(0xFFFFEDD5);

  // Trạng thái
  static const success = Color(0xFF10B981);
  static const warning = Color(0xFFF59E0B);
  static const danger = Color(0xFFEF4444);
  static const purple = Color(0xFF8B5CF6);

  // Nền & chữ
  static const background = Color(0xFFF4F8FB);
  static const surface = Colors.white;
  static const border = Color(0xFFE2E8F0);
  static const textPrimary = Color(0xFF0F172A);
  static const textSecondary = Color(0xFF64748B);
  static const textHint = Color(0xFF94A3B8);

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
