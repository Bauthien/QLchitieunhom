import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme/app_colors.dart';

/// Thiết lập cá nhân lưu trên máy (SharedPreferences): chế độ sáng / tối, có hiện thông báo nổi hay không.
class ThemeProvider extends ChangeNotifier {
  static const _key = 'dark_mode';
  static const _popupKey = 'show_popups';
  bool get isDark => AppColors.isDark;

  /// Hiện thông báo nổi (snackbar) khi có tin realtime. Tắt thì vẫn có trong chuông thông báo.
  bool showPopups = true;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    AppColors.isDark = prefs.getBool(_key) ?? false;
    showPopups = prefs.getBool(_popupKey) ?? true;
    notifyListeners();
  }

  Future<void> setShowPopups(bool value) async {
    showPopups = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_popupKey, value);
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
