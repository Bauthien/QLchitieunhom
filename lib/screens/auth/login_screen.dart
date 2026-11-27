import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common.dart';
import 'auth_layout.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';
import 'verify_email_screen.dart';

/// [CHỨC NĂNG] Đăng nhập (email/mật khẩu + Google + Facebook).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _googleLoading = false;
  bool _facebookLoading = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await context.read<AuthProvider>().login(_email.text, _password.text);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'EMAIL_NOT_VERIFIED') {
        showSnack(context, e.message);
        Navigator.push(context, MaterialPageRoute(
          builder: (_) => VerifyEmailScreen(email: e.data?['email'] ?? _email.text.trim(), demoOtp: e.data?['devOtp']),
        ));
      } else {
        showSnack(context, e.message, error: true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _google() async {
    setState(() => _googleLoading = true);
    try {
      await context.read<AuthProvider>().loginWithGoogle();
    } catch (e) {
      if (mounted) showSnack(context, e is ApiException ? e.message : 'Đăng nhập Google thất bại: $e', error: true);
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  Future<void> _facebook() async {
    setState(() => _facebookLoading = true);
    try {
      await context.read<AuthProvider>().loginWithFacebook();
    } catch (e) {
      if (mounted) showSnack(context, e is ApiException ? e.message : 'Đăng nhập Facebook thất bại: $e', error: true);
    } finally {
      if (mounted) setState(() => _facebookLoading = false);
    }
  }

  void _fillDemo(String email, String pass) {
    _email.text = email;
    _password.text = pass;
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      title: 'Chào mừng trở lại',
      subtitle: 'Đăng nhập để tiếp tục mua sắm cùng nhóm',
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            validator: Validators.email,
            decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline_rounded)),
          ),
          const SizedBox(height: 14),
          PasswordField(
            controller: _password,
            validator: (v) => (v == null || v.isEmpty) ? 'Vui lòng nhập mật khẩu' : null,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _login(),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotPasswordScreen())),
              child: const Text('Quên mật khẩu?'),
            ),
          ),
          const SizedBox(height: 4),
          PrimaryButton(label: 'Đăng nhập', icon: Icons.login_rounded, loading: _loading, onPressed: _login),
          const SizedBox(height: 18),
          const Row(children: [
            Expanded(child: Divider()),
            Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('hoặc', style: TextStyle(color: AppColors.textSecondary))),
            Expanded(child: Divider()),
          ]),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: _googleLoading ? null : _google,
            icon: _googleLoading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const _GoogleMark(),
            label: const Text('Đăng nhập bằng Google'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _facebookLoading ? null : _facebook,
            icon: _facebookLoading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.facebook_rounded, color: Color(0xFF1877F2)),
            label: const Text('Đăng nhập bằng Facebook'),
          ),
          const SizedBox(height: 18),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Text('Chưa có tài khoản?', style: TextStyle(color: AppColors.textSecondary)),
            TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
              child: const Text('Đăng ký ngay', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 8),
          // Tài khoản mẫu để demo nhanh
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Tài khoản demo (bấm để điền):', style: TextStyle(fontSize: 12, color: AppColors.navy, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ActionChip(
                  avatar: const Icon(Icons.admin_panel_settings_rounded, size: 18, color: AppColors.primaryDark),
                  label: const Text('Admin'),
                  onPressed: () => _fillDemo('admin@qlchitieu.com', 'Admin@123'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.person_rounded, size: 18, color: AppColors.primaryDark),
                  label: const Text('Member'),
                  onPressed: () => _fillDemo('member@qlchitieu.com', 'Member@123'),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _GoogleMark extends StatelessWidget {
  const _GoogleMark();
  @override
  Widget build(BuildContext context) => const Text('G',
      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF4285F4)));
}
