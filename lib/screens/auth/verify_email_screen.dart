import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common.dart';
import 'auth_layout.dart';

/// [CHỨC NĂNG - điểm cộng] Xác thực người dùng qua email bằng mã OTP 6 số.
class VerifyEmailScreen extends StatefulWidget {
  final String email;
  final String? demoOtp;
  const VerifyEmailScreen({super.key, required this.email, this.demoOtp});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _otp = TextEditingController();
  bool _loading = false;
  String? _demoOtp;
  int _cooldown = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _demoOtp = widget.demoOtp;
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _cooldown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_cooldown <= 1) t.cancel();
      if (mounted) setState(() => _cooldown--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_otp.text.trim().length != 6) {
      showSnack(context, 'Vui lòng nhập đủ 6 số', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      await context.read<AuthProvider>().verifyEmail(widget.email, _otp.text.trim());
      if (!mounted) return;
      showSnack(context, 'Xác thực email thành công!');
      Navigator.of(context).popUntil((r) => r.isFirst); // về AuthGate -> vào app
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    try {
      final otp = await context.read<AuthProvider>().resendOtp(widget.email);
      if (!mounted) return;
      setState(() => _demoOtp = otp);
      showSnack(context, 'Đã gửi lại mã OTP');
      _startTimer();
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      title: 'Xác thực email',
      subtitle: 'Nhập mã 6 số đã được gửi tới ${widget.email}',
      showBack: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_demoOtp != null) ...[DemoOtpBanner(_demoOtp!), const SizedBox(height: 16)],
        OtpInput(controller: _otp, onCompleted: (_) => _verify()),
        const SizedBox(height: 22),
        PrimaryButton(label: 'Xác nhận', icon: Icons.verified_rounded, loading: _loading, onPressed: _verify),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('Không nhận được mã?', style: TextStyle(color: AppColors.textSecondary)),
          TextButton(
            onPressed: _cooldown > 0 ? null : _resend,
            child: Text(_cooldown > 0 ? 'Gửi lại sau ${_cooldown}s' : 'Gửi lại mã'),
          ),
        ]),
      ]),
    );
  }
}

/// Ô nhập OTP 6 số, chữ to, giãn cách.
class OtpInput extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onCompleted;
  const OtpInput({super.key, required this.controller, this.onCompleted});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      maxLength: 6,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 14, color: AppColors.navy),
      decoration: const InputDecoration(counterText: '', hintText: '------'),
      onChanged: (v) {
        if (v.length == 6) onCompleted?.call(v);
      },
    );
  }
}
