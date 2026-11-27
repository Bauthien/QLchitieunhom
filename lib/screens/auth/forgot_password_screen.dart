import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/validators.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common.dart';
import 'auth_layout.dart';
import 'verify_email_screen.dart';

/// [CHỨC NĂNG - điểm cộng] Quên mật khẩu: nhập email -> nhận OTP -> đặt mật khẩu mới.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _otp = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _otpSent = false;
  bool _loading = false;
  String? _demoOtp;

  @override
  void dispose() {
    for (final c in [_email, _otp, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _sendOtp() async {
    if (Validators.email(_email.text) != null) {
      _form.currentState!.validate();
      return;
    }
    setState(() => _loading = true);
    try {
      final otp = await context.read<AuthProvider>().forgotPassword(_email.text);
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _demoOtp = otp;
      });
      showSnack(context, 'Đã gửi mã OTP tới email của bạn');
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reset() async {
    if (!_form.currentState!.validate()) return;
    if (_otp.text.trim().length != 6) {
      showSnack(context, 'Vui lòng nhập đủ 6 số OTP', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      await context.read<AuthProvider>().resetPassword(_email.text, _otp.text, _password.text);
      if (!mounted) return;
      showSnack(context, 'Đặt lại mật khẩu thành công, hãy đăng nhập lại');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      title: 'Quên mật khẩu',
      subtitle: _otpSent ? 'Nhập mã OTP và mật khẩu mới' : 'Nhập email đã đăng ký để nhận mã OTP',
      showBack: true,
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: _email,
            enabled: !_otpSent,
            keyboardType: TextInputType.emailAddress,
            validator: Validators.email,
            decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline_rounded)),
          ),
          if (!_otpSent) ...[
            const SizedBox(height: 22),
            PrimaryButton(label: 'Gửi mã OTP', icon: Icons.send_rounded, loading: _loading, onPressed: _sendOtp),
          ] else ...[
            const SizedBox(height: 16),
            if (_demoOtp != null) ...[DemoOtpBanner(_demoOtp!), const SizedBox(height: 16)],
            OtpInput(controller: _otp),
            const SizedBox(height: 14),
            PasswordField(controller: _password, label: 'Mật khẩu mới', validator: Validators.password),
            const SizedBox(height: 14),
            PasswordField(
              controller: _confirm,
              label: 'Nhập lại mật khẩu mới',
              textInputAction: TextInputAction.done,
              validator: (v) => v != _password.text ? 'Mật khẩu nhập lại không khớp' : null,
            ),
            const SizedBox(height: 22),
            PrimaryButton(label: 'Đặt lại mật khẩu', icon: Icons.lock_reset_rounded, loading: _loading, onPressed: _reset),
            TextButton(onPressed: _loading ? null : _sendOtp, child: const Text('Gửi lại mã OTP')),
          ],
        ]),
      ),
    );
  }
}
