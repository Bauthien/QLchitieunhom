import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/validators.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common.dart';

/// [CHỨC NĂNG] Đổi mật khẩu (dùng cho cả Admin và Member).
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit(bool hasPassword) async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    final ok = await runAction(
      context,
      () => context.read<AuthProvider>().changePassword(hasPassword ? _current.text : null, _new.text),
      success: 'Đổi mật khẩu thành công',
    );
    if (!mounted) return;
    setState(() => _loading = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final hasPassword = context.watch<AuthProvider>().user?.hasPassword ?? true;
    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: const Text('Đổi mật khẩu')),
      body: ResponsiveCenter(
        maxWidth: 520,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!hasPassword)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 14),
                        child: Text('Tài khoản đăng nhập bằng Google chưa có mật khẩu. Bạn có thể đặt mật khẩu để đăng nhập bằng email.'),
                      ),
                    if (hasPassword) ...[
                      PasswordField(
                        controller: _current,
                        label: 'Mật khẩu hiện tại',
                        validator: (v) => (v == null || v.isEmpty) ? 'Vui lòng nhập mật khẩu hiện tại' : null,
                      ),
                      const SizedBox(height: 14),
                    ],
                    PasswordField(
                      controller: _new,
                      label: 'Mật khẩu mới',
                      validator: (v) {
                        final err = Validators.password(v);
                        if (err != null) return err;
                        if (hasPassword && v == _current.text) return 'Mật khẩu mới phải khác mật khẩu cũ';
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    PasswordField(
                      controller: _confirm,
                      label: 'Nhập lại mật khẩu mới',
                      textInputAction: TextInputAction.done,
                      validator: (v) => v != _new.text ? 'Mật khẩu nhập lại không khớp' : null,
                    ),
                    const SizedBox(height: 22),
                    PrimaryButton(
                      label: 'Lưu mật khẩu',
                      icon: Icons.lock_rounded,
                      loading: _loading,
                      onPressed: () => _submit(hasPassword),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
