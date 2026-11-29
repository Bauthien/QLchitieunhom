import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Navigator gốc của app (gắn vào MaterialApp) để hiện thông báo và về trang chủ từ bất cứ đâu.
final appNavigatorKey = GlobalKey<NavigatorState>();

/// Shell đang mở (Member / Admin) đăng ký hàm chọn tab Trang chủ / Tổng quan.
class AppShells {
  static VoidCallback? goHome;
}

/// Đóng mọi trang đang mở chồng lên nhau, về đúng tab Trang chủ (member) hoặc Tổng quan (admin).
void goHome(BuildContext context) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  AppShells.goHome?.call();
}

/// Mở một trang; nếu trang đang ở trên cùng đã là trang đó ([key] giống nhau) thì không mở chồng thêm.
/// Tránh bấm "Xem" nhiều lần rồi phải bấm quay lại nhiều lần.
Future<T?> pushPage<T>(BuildContext context, Widget page, {String? key}) {
  final nav = Navigator.of(context);
  if (key != null) {
    String? top;
    nav.popUntil((r) {
      top = r.settings.name;
      return true; // chỉ đọc tên trang trên cùng, không đóng gì
    });
    if (top == key) return Future.value(null);
  }
  return nav.push<T>(MaterialPageRoute(settings: RouteSettings(name: key), builder: (_) => page));
}

/// Nút "Về trang chủ" trên thanh tiêu đề. Chỉ hiện khi đang ở trang con (có trang để quay lại).
class HomeButton extends StatelessWidget {
  const HomeButton({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Navigator.of(context).canPop()) return const SizedBox.shrink();
    return IconButton(tooltip: 'Về trang chủ', icon: const Icon(Icons.home_rounded), onPressed: () => goHome(context));
  }
}

/// Thông báo nổi ở TRÊN CÙNG màn hình: có nút tắt, tự tắt sau 5 giây, có thể kèm nút "Xem".
/// Chỉ một thông báo hiện cùng lúc, thông báo mới thay thông báo cũ.
class TopNotice {
  static OverlayEntry? _entry;
  static Timer? _timer;

  static void show(
    String message, {
    bool error = false,
    Color? color,
    IconData? icon,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 5),
  }) {
    final overlay = appNavigatorKey.currentState?.overlay;
    if (overlay == null) return;
    hide();
    final entry = OverlayEntry(
      builder: (_) => _TopNoticeView(
        message: message,
        color: color ?? (error ? AppColors.danger : const Color(0xFF0C4A6E)),
        icon: icon ?? (error ? Icons.error_outline_rounded : Icons.notifications_active_rounded),
        actionLabel: actionLabel,
        onAction: onAction == null
            ? null
            : () {
                hide();
                onAction();
              },
        onClose: hide,
      ),
    );
    _entry = entry;
    overlay.insert(entry);
    _timer = Timer(duration, hide);
  }

  static void hide() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry = null;
  }
}

class _TopNoticeView extends StatelessWidget {
  final String message;
  final Color color;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onClose;
  const _TopNoticeView({
    required this.message,
    required this.color,
    required this.icon,
    this.actionLabel,
    this.onAction,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + 12;
    return Positioned(
      top: top,
      left: 12,
      right: 12,
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          builder: (_, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, -24 * (1 - t)), child: child)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Material(
              color: color,
              elevation: 8,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                child: Row(children: [
                  Icon(icon, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(message, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  if (actionLabel != null)
                    TextButton(
                      onPressed: onAction,
                      style: TextButton.styleFrom(foregroundColor: Colors.white),
                      child: Text(actionLabel!, style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: onClose,
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
