import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/validators.dart';
import '../../data/models/models.dart';
import '../../data/services/me_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/common.dart';

/// [DÙNG CHUNG] Thiết lập cá nhân: giao diện tối, thông báo nổi, ngân sách cá nhân (member).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();
    final isAdmin = context.read<AuthProvider>().isAdmin;
    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: const Text('Thiết lập cá nhân')),
      body: ResponsiveCenter(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionTitle('Giao diện và thông báo'),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: Icon(theme.isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded, color: AppColors.primaryDark),
                    title: const Text('Giao diện tối', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Lưu trên máy này'),
                    value: theme.isDark,
                    onChanged: (v) => context.read<ThemeProvider>().setDark(v, context),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  SwitchListTile(
                    secondary: const Icon(Icons.campaign_outlined, color: AppColors.primaryDark),
                    title: const Text('Hiện thông báo nổi', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Tắt thì thông báo vẫn có trong chuông, chỉ không bật lên giữa màn hình'),
                    value: theme.showPopups,
                    onChanged: (v) => context.read<ThemeProvider>().setShowPopups(v),
                  ),
                ],
              ),
            ),
            if (!isAdmin) ...[const SectionTitle('Ngân sách cá nhân'), const PersonalBudgetCard(showDetail: true)],
          ],
        ),
      ),
    );
  }
}

/// Thẻ ngân sách cá nhân tháng này: hạn mức, đã chi (đơn riêng + phần mình chịu trong các nhóm), sửa hạn mức.
/// [showDetail]: hiện chi tiết theo từng nhóm. Ở trang chủ thì ẩn thẻ khi chưa đặt ngân sách ([hideWhenUnset]).
class PersonalBudgetCard extends StatefulWidget {
  final bool showDetail;
  final bool hideWhenUnset;
  const PersonalBudgetCard({super.key, this.showDetail = false, this.hideWhenUnset = false});

  @override
  State<PersonalBudgetCard> createState() => PersonalBudgetCardState();
}

class PersonalBudgetCardState extends State<PersonalBudgetCard> {
  final _service = MeService();
  late Future<PersonalBudget> _future = _service.budget();

  void reload() => setState(() => _future = _service.budget());

  Future<void> _edit(PersonalBudget b) async {
    final ctrl = TextEditingController(text: b.monthlyLimit > 0 ? Fmt.money(b.monthlyLimit).replaceAll(' ₫', '') : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ngân sách cá nhân mỗi tháng'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Tính cả đơn mua riêng và phần bạn phải chịu trong các nhóm. Dùng đến 80% và khi vượt sẽ có cảnh báo.',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration: const InputDecoration(labelText: 'Hạn mức (₫)', hintText: 'Để trống hoặc 0 để tắt'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')),
          FilledButton(
            onPressed: () async {
              if (await runAction(c, () => _service.setBudget(Validators.parseNumber(ctrl.text)), success: 'Đã lưu') && c.mounted) {
                Navigator.pop(c, true);
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (ok == true) reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PersonalBudget>(
      future: _future,
      builder: (context, snap) {
        final b = snap.data;
        if (b == null) {
          if (widget.hideWhenUnset) return const SizedBox.shrink();
          return snap.hasError
              ? ErrorView(error: snap.error!, onRetry: reload)
              : const Card(child: SizedBox(height: 100, child: LoadingView()));
        }
        if (widget.hideWhenUnset && b.monthlyLimit <= 0) return const SizedBox.shrink();
        final ratio = b.ratio;
        final color = ratio > 1 ? AppColors.danger : (ratio >= 0.8 ? AppColors.warning : AppColors.primary);
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.account_balance_wallet_outlined, color: color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Chi tiêu cá nhân tháng ${b.month}/${b.year}',
                        style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy),
                      ),
                    ),
                    TextButton(onPressed: () => _edit(b), child: Text(b.monthlyLimit > 0 ? 'Sửa' : 'Đặt ngân sách')),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  b.monthlyLimit > 0 ? '${Fmt.money(b.spent)} / ${Fmt.money(b.monthlyLimit)}' : Fmt.money(b.spent),
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color),
                ),
                if (b.monthlyLimit > 0) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: ratio.clamp(0.0, 1.0),
                      minHeight: 10,
                      backgroundColor: AppColors.primarySoft,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ratio > 1
                        ? 'Đã vượt ${Fmt.money(b.spent - b.monthlyLimit)}'
                        : 'Còn lại ${Fmt.money(b.monthlyLimit - b.spent)} (${(ratio * 100).toStringAsFixed(0)}%)',
                    style: TextStyle(fontSize: 12, color: ratio > 1 ? AppColors.danger : AppColors.textSecondary),
                  ),
                ],
                if (widget.showDetail) ...[
                  const Divider(height: 24),
                  _line('Đơn mua riêng', b.personalOrders),
                  for (final g in b.byGroup) _line('Phần của bạn ở nhóm ${g.groupName}', g.amount),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _line(String label, double v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: TextStyle(color: AppColors.textSecondary)),
        ),
        Text(Fmt.money(v), style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}
