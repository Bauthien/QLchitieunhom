import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/common.dart';
import 'change_password_screen.dart';

/// [DÙNG CHUNG] Tài khoản: thông tin cá nhân, sửa hồ sơ, đổi mật khẩu, đăng xuất.
class ProfileScreen extends StatelessWidget {
  /// Các mục bổ sung theo role (VD: member có "Đơn hàng của tôi", "Nhóm của tôi").
  final List<Widget> extraTiles;
  const ProfileScreen({super.key, this.extraTiles = const []});

  Future<void> _logout(BuildContext context) async {
    final ok = await confirmDialog(context, title: 'Đăng xuất', message: 'Bạn có chắc muốn đăng xuất?', confirmText: 'Đăng xuất', danger: true);
    if (!ok || !context.mounted) return;
    context.read<CartProvider>().reset();
    await context.read<AuthProvider>().logout();
    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    if (user == null) return const SizedBox.shrink();

    Widget tile(IconData icon, String title, VoidCallback onTap, {Color? color}) =>
        ProfileMenuTile(icon: icon, title: title, onTap: onTap, color: color);

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(children: [
          // Header
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 20, 20, 28),
            decoration: const BoxDecoration(
              gradient: AppColors.headerGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(children: [
              if (Navigator.canPop(context)) const Align(alignment: Alignment.centerLeft, child: BackButton(color: Colors.white)),
              // Bấm vào ảnh để đổi ảnh đại diện
              GestureDetector(
                onTap: () => _changeAvatar(context),
                child: Stack(clipBehavior: Clip.none, children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: UserAvatar(name: user.fullName, initials: user.initials, url: user.avatarUrl, radius: 40),
                  ),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                      child: const Icon(Icons.photo_camera_rounded, size: 16, color: Colors.white),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              Text(user.fullName, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(user.email, style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: [
                _Badge(user.isAdmin ? 'Quản trị viên' : 'Thành viên', user.isAdmin ? Icons.admin_panel_settings_rounded : Icons.person_rounded),
                if (user.isEmailVerified) const _Badge('Đã xác thực email', Icons.verified_rounded),
                if (user.provider == 'google') const _Badge('Google', Icons.g_mobiledata_rounded),
                if (user.provider == 'facebook') const _Badge('Facebook', Icons.facebook_rounded),
              ]),
            ]),
          ),
          ResponsiveCenter(
            maxWidth: 720,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(children: [
                      _InfoRow(Icons.phone_outlined, 'Số điện thoại', user.phone ?? 'Chưa cập nhật'),
                      _InfoRow(Icons.location_on_outlined, 'Địa chỉ', user.address ?? 'Chưa cập nhật'),
                      _InfoRow(Icons.calendar_today_outlined, 'Ngày tham gia', Fmt.date(user.createdAt)),
                    ]),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Column(children: [
                    tile(Icons.edit_rounded, 'Chỉnh sửa thông tin', () => _editProfile(context)),
                    const Divider(indent: 16, endIndent: 16),
                    tile(Icons.lock_outline_rounded, user.hasPassword ? 'Đổi mật khẩu' : 'Đặt mật khẩu',
                        () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChangePasswordScreen()))),
                    const Divider(indent: 16, endIndent: 16),
                    tile(Icons.alternate_email_rounded, 'Đổi email', () => _changeEmail(context)),
                    for (final t in extraTiles) ...[const Divider(indent: 16, endIndent: 16), t],
                  ]),
                ),
                const SizedBox(height: 14),
                Card(
                  child: SwitchListTile(
                    secondary: Icon(context.watch<ThemeProvider>().isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                        color: AppColors.primaryDark),
                    title: const Text('Giao diện tối', style: TextStyle(fontWeight: FontWeight.w600)),
                    value: context.watch<ThemeProvider>().isDark,
                    onChanged: (v) => context.read<ThemeProvider>().setDark(v, context),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Column(children: [
                    tile(Icons.logout_rounded, 'Đăng xuất', () => _logout(context), color: AppColors.danger),
                    if (!user.isAdmin) ...[
                      const Divider(indent: 16, endIndent: 16),
                      tile(Icons.person_off_outlined, 'Xóa tài khoản', () => _deleteAccount(context), color: AppColors.danger),
                    ],
                  ]),
                ),
                const SizedBox(height: 24),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  /// Đổi email: nhập email mới + mật khẩu -> nhận OTP ở email mới -> nhập OTP.
  Future<void> _changeEmail(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    if (!auth.user!.hasPassword) {
      showSnack(context, 'Hãy đặt mật khẩu trước khi đổi email (mục Đặt mật khẩu)', error: true);
      return;
    }
    final mail = TextEditingController();
    final pass = TextEditingController();
    final otp = TextEditingController();
    var step = 1;
    String? demoOtp;
    await showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setLocal) => AlertDialog(
          title: Text(step == 1 ? 'Đổi email' : 'Nhập mã OTP'),
          content: SizedBox(
            width: 400,
            child: Column(mainAxisSize: MainAxisSize.min, children: step == 1
                ? [
                    TextField(controller: mail, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email mới')),
                    const SizedBox(height: 12),
                    TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Mật khẩu hiện tại')),
                  ]
                : [
                    Text('Mã OTP đã gửi tới ${mail.text.trim()}. Mã có hiệu lực 10 phút.'),
                    if (demoOtp != null) ...[const SizedBox(height: 8), DemoOtpBanner(demoOtp!)],
                    const SizedBox(height: 12),
                    TextField(controller: otp, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Mã OTP')),
                  ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Hủy')),
            FilledButton(
              onPressed: () async {
                if (step == 1) {
                  final err = Validators.email(mail.text);
                  if (err != null) return showSnack(c, err, error: true);
                  try {
                    demoOtp = await auth.requestEmailChange(mail.text, pass.text);
                    setLocal(() => step = 2);
                  } catch (e) {
                    if (c.mounted) showSnack(c, e.toString(), error: true);
                  }
                } else {
                  if (await runAction(c, () => auth.confirmEmailChange(otp.text), success: 'Đã đổi email') && c.mounted) Navigator.pop(c);
                }
              },
              child: Text(step == 1 ? 'Gửi mã OTP' : 'Xác nhận'),
            ),
          ],
        ),
      ),
    );
    for (final x in [mail, pass, otp]) {
      x.dispose();
    }
  }

  /// Xóa tài khoản: nhập mật khẩu (nếu có) và gõ "XÓA".
  Future<void> _deleteAccount(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final cart = context.read<CartProvider>();
    final nav = Navigator.of(context);
    final pass = TextEditingController();
    final confirm = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: AppColors.danger, size: 40),
        title: const Text('Xóa tài khoản'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Thông tin cá nhân sẽ bị xóa, bạn sẽ rời mọi nhóm và không đăng nhập lại được. '
                'Lịch sử đơn hàng, chi tiêu của nhóm vẫn được giữ dưới tên "Người dùng đã xóa". Không thể hoàn tác.'),
            const SizedBox(height: 12),
            if (auth.user!.hasPassword) ...[
              TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Mật khẩu')),
              const SizedBox(height: 12),
            ],
            TextField(controller: confirm, decoration: const InputDecoration(labelText: 'Gõ chữ XÓA để xác nhận')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              final done = await runAction(c, () => auth.deleteAccount(password: pass.text.isEmpty ? null : pass.text, confirm: confirm.text));
              if (done && c.mounted) Navigator.pop(c, true);
            },
            child: const Text('Xóa vĩnh viễn'),
          ),
        ],
      ),
    );
    pass.dispose();
    confirm.dispose();
    if (ok == true) {
      cart.reset();
      nav.popUntil((r) => r.isFirst);
    }
  }

  Future<void> _changeAvatar(BuildContext context) async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, imageQuality: 85);
    if (file == null || !context.mounted) return;
    await runAction(context, () => context.read<AuthProvider>().updateAvatar(file), success: 'Đã đổi ảnh đại diện');
  }

  Future<void> _editProfile(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final user = auth.user!;
    final form = GlobalKey<FormState>();
    final name = TextEditingController(text: user.fullName);
    final phone = TextEditingController(text: user.phone);
    final address = TextEditingController(text: user.address);

    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Chỉnh sửa thông tin'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: form,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Họ và tên'), validator: (v) => Validators.required(v, 'họ tên')),
              const SizedBox(height: 12),
              TextFormField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Số điện thoại'),
                validator: (v) => Validators.phone(v, required: false),
              ),
              const SizedBox(height: 12),
              TextFormField(controller: address, maxLines: 2, decoration: const InputDecoration(labelText: 'Địa chỉ nhận hàng')),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Hủy')),
          FilledButton(
            onPressed: () async {
              if (!form.currentState!.validate()) return;
              final ok = await runAction(
                c,
                () => auth.updateProfile(
                  fullName: name.text.trim(),
                  phone: phone.text.trim().isEmpty ? null : phone.text.trim(),
                  address: address.text.trim().isEmpty ? null : address.text.trim(),
                ),
                success: 'Đã cập nhật thông tin',
              );
              if (ok && c.mounted) Navigator.pop(c);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }
}

/// Một dòng menu trong trang Tài khoản (icon có nền màu nhạt).
class ProfileMenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color? color;
  const ProfileMenuTile({super.key, required this.icon, required this.title, required this.onTap, this.color});

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: (color ?? AppColors.primary).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: color ?? AppColors.primary, size: 22),
        ),
        title: Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      );
}

class _Badge extends StatelessWidget {
  final String text;
  final IconData icon;
  const _Badge(this.text, this.icon);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow(this.icon, this.label, this.value);

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        leading: Icon(icon, color: AppColors.textSecondary),
        title: Text(label, style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        subtitle: Text(value, style: TextStyle(color: AppColors.textPrimary, fontSize: 15, fontWeight: FontWeight.w500)),
      );
}
