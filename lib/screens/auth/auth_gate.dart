import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../admin/admin_shell.dart';
import '../member/member_shell.dart';
import 'login_screen.dart';

/// Điều hướng theo trạng thái đăng nhập + ROLE:
///   chưa đăng nhập -> LoginScreen
///   Admin          -> AdminShell  (screens/admin/)
///   Member         -> MemberShell (screens/member/)
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (!auth.initialized) return const _Splash();
    final user = auth.user;
    if (user == null) return const LoginScreen();
    // Key theo user để reset toàn bộ state khi đổi tài khoản
    return user.isAdmin ? AdminShell(key: ValueKey('admin-${user.id}')) : MemberShell(key: ValueKey('member-${user.id}'));
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: AppColors.headerGradient),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppLogo(size: 84),
            SizedBox(height: 20),
            Text('QL Chi Tiêu Nhóm', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
            SizedBox(height: 24),
            CircularProgressIndicator(color: Colors.white),
          ]),
        ),
      ),
    );
  }
}

/// Logo ứng dụng.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 64});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Stack(alignment: Alignment.center, children: [
        Icon(Icons.shopping_basket_rounded, size: size * 0.56, color: AppColors.primary),
        Positioned(
          right: size * 0.14,
          bottom: size * 0.14,
          child: Container(
            padding: EdgeInsets.all(size * 0.04),
            decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
            child: Icon(Icons.groups_rounded, size: size * 0.2, color: Colors.white),
          ),
        ),
      ]),
    );
  }
}
