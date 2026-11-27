import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'auth_gate.dart';

/// Khung chung cho các màn hình đăng nhập/đăng ký.
/// Web (rộng): chia đôi - bên trái banner giới thiệu, bên phải form.
/// Mobile: header gradient phía trên, form bên dưới.
class AuthLayout extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final bool showBack;

  const AuthLayout({super.key, required this.title, required this.subtitle, required this.child, this.showBack = false});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final form = Container(
      constraints: const BoxConstraints(maxWidth: 440),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: AppColors.navy.withValues(alpha: 0.08), blurRadius: 30, offset: const Offset(0, 12))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: AppColors.navy)),
        const SizedBox(height: 6),
        Text(subtitle, style: const TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 24),
        child,
      ]),
    );

    if (wide) {
      return Scaffold(
        body: Row(children: [
          const Expanded(flex: 5, child: _HeroPanel()),
          Expanded(
            flex: 5,
            child: Stack(children: [
              Center(child: SingleChildScrollView(padding: const EdgeInsets.all(32), child: form)),
              if (showBack) const Positioned(top: 16, left: 16, child: BackButton()),
            ]),
          ),
        ]),
      );
    }

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(24, MediaQuery.paddingOf(context).top + 24, 24, 70),
            decoration: const BoxDecoration(
              gradient: AppColors.headerGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
            ),
            child: Column(children: [
              if (showBack) const Align(alignment: Alignment.centerLeft, child: BackButton(color: Colors.white)),
              const AppLogo(size: 64),
              const SizedBox(height: 12),
              const Text('QL Chi Tiêu Nhóm', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Mua chung tiện lợi - Chia tiền minh bạch',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
            ]),
          ),
          Transform.translate(
            offset: const Offset(0, -44),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: form),
          ),
        ]),
      ),
    );
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel();

  @override
  Widget build(BuildContext context) {
    Widget feature(IconData icon, String title, String desc) => Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 2),
                Text(desc, style: TextStyle(color: Colors.white.withValues(alpha: 0.8))),
              ]),
            ),
          ]),
        );

    return Container(
      decoration: const BoxDecoration(gradient: AppColors.headerGradient),
      padding: const EdgeInsets.all(56),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        const AppLogo(size: 72),
        const SizedBox(height: 28),
        const Text('QL Chi Tiêu Nhóm',
            style: TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, height: 1.1)),
        const SizedBox(height: 12),
        Text('Đặt mua đồ dùng chung cho phòng trọ, câu lạc bộ, lớp học\nvà theo dõi chi tiêu của cả nhóm ở một nơi.',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 16, height: 1.5)),
        const SizedBox(height: 40),
        feature(Icons.storefront_rounded, 'Mua sắm dễ dàng', 'Hàng trăm sản phẩm thiết yếu, đặt hàng chỉ vài chạm'),
        feature(Icons.pie_chart_rounded, 'Thống kê chi tiêu nhóm', 'Biết ai đã chi bao nhiêu, mỗi người cần đóng bao nhiêu'),
        feature(Icons.qr_code_2_rounded, 'Thanh toán QR', 'Hỗ trợ VietQR và VNPay nhanh chóng'),
      ]),
    );
  }
}
