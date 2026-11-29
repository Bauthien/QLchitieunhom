import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme/app_colors.dart';

/// Chế độ sáng / tối. Lưu lựa chọn vào máy (SharedPreferences).
class ThemeProvider extends ChangeNotifier {
  static const _key = 'dark_mode';
  bool get isDark => AppColors.isDark;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    AppColors.isDark = prefs.getBool(_key) ?? false;
    notifyListeners();
  }

  /// Đổi chế độ rồi vẽ lại toàn bộ màn hình (kể cả màn hình đang mở) để màu mới có hiệu lực ngay.
  Future<void> setDark(bool value, BuildContext context) async {
    AppColors.isDark = value;
    notifyListeners();
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    (context.findRootAncestorStateOfType<NavigatorState>()?.context as Element?)?.visitChildren(rebuild);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }
}
