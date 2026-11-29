import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/network/realtime_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/services/group_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common.dart';
import '../../../widgets/pagination_bar.dart';
import '../../shared/order_detail_screen.dart';

/// [MEMBER] Quỹ nhóm: số dư, mục tiêu góp tháng này, ai đã góp bao nhiêu, lịch sử thu chi, nạp quỹ.
class GroupFundScreen extends StatefulWidget {
  final int groupId;
  const GroupFundScreen({super.key, required this.groupId});

  /// Mở luồng nạp quỹ (chọn số tiền -> quét VietQR). Trả về true nếu đã nạp xong.
  static Future<bool> startTopUp(BuildContext context, {required int groupId, double suggested = 0}) async {
    final amount = await showDialog<int>(
      context: context,
      builder: (_) => _AmountDialog(suggested: suggested),
    );
    if (amount == null || !context.mounted) return false;
    try {
      final r = await GroupService().topUp(groupId, amount);
      if (!context.mounted) return false;
      final done = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => _TopUpScreen(groupId: groupId, transaction: r.transaction, payment: r.payment),
        ),
      );
      return done == true;
    } catch (e) {
      if (context.mounted) showSnack(context, e.toString(), error: true);
      return false;
    }
  }

  @override
  State<GroupFundScreen> createState() => _GroupFundScreenState();
}

class _GroupFundScreenState extends State<GroupFundScreen> {
  final _service = GroupService();
  late Future<GroupFund> _future;
  int _page = 1;
  StreamSubscription<RealtimeEvent>? _realtime;

  @override
  void initState() {
    super.initState();
    _load();
    // Thành viên khác nạp quỹ / đặt hàng bằng quỹ thì số dư cập nhật ngay
    _realtime = RealtimeService.instance.events.where((e) => e.touchesGroup(widget.groupId)).listen((_) {
      if (mounted) setState(_load);
    });
  }

  @override
  void dispose() {
    _realtime?.cancel();
    super.dispose();
  }

  void _load() => _future = _service.fund(widget.groupId, page: _page);

  Future<void> _topUp(GroupFund f) async {
    final me = context.read<AuthProvider>().user?.id;
    final mine = f.members.where((m) => m.userId == me).firstOrNull;
    final remaining = mine == null ? 0.0 : (mine.target - mine.contributed).clamp(0, double.infinity).toDouble();
    if (await GroupFundScreen.startTopUp(context, groupId: widget.groupId, suggested: remaining) && mounted) setState(_load);
  }

  /// Trưởng nhóm trả lại toàn bộ quỹ còn lại cho người đã nạp (theo phần tiền của từng người còn trong quỹ).
  Future<void> _returnFund(GroupFund f) async {
    final ok = await confirmDialog(
      context,
      title: 'Trả lại quỹ cho thành viên',
      message:
          'Quỹ còn ${Fmt.money(f.balance)}. App trả lại cho từng người đúng phần tiền họ đã nạp mà chưa dùng, '
          'quỹ về 0 ₫. Dùng khi không dùng quỹ nữa hoặc trước khi xóa nhóm.',
      confirmText: 'Trả lại',
    );
    if (!ok || !mounted) return;
    if (await runAction(context, () => _service.returnFund(widget.groupId), success: 'Đã trả lại tiền quỹ') && mounted) setState(_load);
  }

  Future<void> _continuePending(FundTransaction t) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('Lệnh nạp ${t.code} · ${Fmt.money(t.amount)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            ListTile(
              leading: const Icon(Icons.verified_rounded, color: AppColors.success),
              title: const Text('Giả lập đã chuyển khoản'),
              onTap: () => Navigator.pop(c, 'pay'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
              title: const Text('Hủy lệnh nạp'),
              onTap: () => Navigator.pop(c, 'cancel'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    final ok = await runAction(
      context,
      () => action == 'pay' ? _service.simulateTopUp(widget.groupId, t.id) : _service.cancelTopUp(widget.groupId, t.id),
      success: action == 'pay' ? 'Đã cộng ${Fmt.money(t.amount)} vào quỹ' : 'Đã hủy lệnh nạp',
    );
    if (ok && mounted) setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: const Text('Quỹ nhóm')),
      body: FutureBuilder<GroupFund>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => setState(_load));
          if (!snap.hasData) return const LoadingView();
          final f = snap.data!;
          return RefreshIndicator(
            onRefresh: () async => setState(_load),
            child: ResponsiveCenter(
              maxWidth: 860,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  FundSummaryCard(
                    balance: f.balance,
                    contributed: f.contributedThisMonth,
                    target: f.monthlyTarget,
                    onTopUp: () => _topUp(f),
                  ),
                  if (f.balance > 0 && f.ownerId == context.read<AuthProvider>().user?.id) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _returnFund(f),
                        icon: const Icon(Icons.undo_rounded),
                        label: const Text('Trả lại quỹ cho thành viên'),
                      ),
                    ),
                  ],
                  SectionTitle('Đóng góp tháng ${DateTime.now().month}'),
                  Card(
                    child: Column(
                      children: [
                        for (var i = 0; i < f.members.length; i++) ...[
                          if (i > 0) const Divider(indent: 16, endIndent: 16, height: 1),
                          _memberRow(f.members[i]),
                        ],
                      ],
                    ),
                  ),
                  const SectionTitle('Lịch sử quỹ'),
                  if (f.transactions.items.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Chưa có giao dịch nào', textAlign: TextAlign.center),
                      ),
                    )
                  else
                    Card(
                      child: Column(
                        children: [
                          for (var i = 0; i < f.transactions.items.length; i++) ...[
                            if (i > 0) const Divider(indent: 16, endIndent: 16, height: 1),
                            _txRow(f.transactions.items[i]),
                          ],
                        ],
                      ),
                    ),
                  PaginationBar(
                    page: f.transactions.page,
                    totalPages: f.transactions.totalPages,
                    totalItems: f.transactions.totalItems,
                    onPageChanged: (p) => setState(() {
                      _page = p;
                      _load();
                    }),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _memberRow(FundMember m) {
    final done = m.target > 0 && m.contributed >= m.target;
    final ratio = m.target > 0 ? (m.contributed / m.target).clamp(0, 1).toDouble() : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          UserAvatar(
            name: m.name,
            initials: m.name.trim().isEmpty ? '?' : m.name.trim().split(' ').last[0].toUpperCase(),
            url: m.avatarUrl,
            radius: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    Text(
                      m.target > 0 ? '${Fmt.compact(m.contributed)} / ${Fmt.compact(m.target)}' : Fmt.money(m.contributed),
                      style: TextStyle(fontWeight: FontWeight.w700, color: done ? AppColors.success : AppColors.navy),
                    ),
                  ],
                ),
                if (m.target > 0) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 6,
                      backgroundColor: AppColors.primarySoft,
                      color: done ? AppColors.success : AppColors.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _txRow(FundTransaction t) {
    final me = context.read<AuthProvider>().user?.id;
    final (label, icon) = switch (t.type) {
      'TopUp' => ('Nạp quỹ', Icons.add_circle_rounded),
      'Payment' => ('Trả đơn hàng', Icons.shopping_bag_rounded),
      'Withdraw' => ('Trả lại tiền quỹ', Icons.undo_rounded),
      _ => ('Hoàn tiền đơn hàng', Icons.currency_exchange_rounded),
    };
    final color = t.isPending ? AppColors.warning : (t.isIncome ? AppColors.success : AppColors.danger);
    return ListTile(
      onTap: t.isPending && t.userId == me
          ? () => _continuePending(t)
          : t.orderId != null
          ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: t.orderId!)))
          : null,
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(icon, color: color),
      ),
      title: Text('$label · ${t.userName}', style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text('${t.note ?? t.code} · ${Fmt.dateTime(t.createdAt)}'),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${t.isIncome ? '+' : '-'}${Fmt.money(t.amount)}',
            style: TextStyle(fontWeight: FontWeight.w800, color: color),
          ),
          if (t.isPending) const Text('Chờ chuyển khoản', style: TextStyle(fontSize: 11, color: AppColors.warning)),
        ],
      ),
    );
  }
}

/// Thẻ tóm tắt quỹ (dùng ở trang nhóm và trang quỹ): số dư + đã góp tháng này / mục tiêu (ngân sách tháng).
class FundSummaryCard extends StatelessWidget {
  final double balance;
  final double contributed;
  final double target;
  final VoidCallback? onTopUp;
  final VoidCallback? onOpen;
  const FundSummaryCard({super.key, required this.balance, required this.contributed, required this.target, this.onTopUp, this.onOpen});

  @override
  Widget build(BuildContext context) {
    final ratio = target > 0 ? (contributed / target).clamp(0, 1).toDouble() : 0.0;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Icon(Icons.savings_rounded, color: AppColors.primaryDark),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Quỹ nhóm', style: TextStyle(color: AppColors.textSecondary)),
                        Text(
                          Fmt.money(balance),
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.navy),
                        ),
                      ],
                    ),
                  ),
                  if (onTopUp != null)
                    FilledButton.icon(onPressed: onTopUp, icon: const Icon(Icons.add_rounded), label: const Text('Nạp quỹ')),
                  if (onOpen != null) Icon(Icons.chevron_right_rounded, color: AppColors.textHint),
                ],
              ),
              if (target > 0) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(
                      child: Text('Đã góp tháng này', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Text(
                      '${Fmt.compact(contributed)} / ${Fmt.compact(target)}',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(value: ratio, minHeight: 10, backgroundColor: AppColors.primarySoft),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Chọn số tiền nạp: gợi ý phần còn thiếu của mình + các mức nhanh, hoặc tự nhập.
class _AmountDialog extends StatefulWidget {
  final double suggested;
  const _AmountDialog({required this.suggested});

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  final _text = TextEditingController();
  String? _error;

  List<int> get _quick => {if (widget.suggested >= 10000) widget.suggested.round(), 50000, 100000, 200000, 500000}.toList();

  @override
  void initState() {
    super.initState();
    if (widget.suggested >= 10000) _set(widget.suggested.round());
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _set(int v) => _text.text = Fmt.money(v).replaceAll(' ₫', '');
  int get _value => int.tryParse(_text.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  void _submit() {
    final v = _value;
    if (v < 10000) return setState(() => _error = 'Số tiền nạp tối thiểu 10.000 ₫');
    if (v % 1000 != 0) return setState(() => _error = 'Số tiền phải là bội số của 1.000 ₫');
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nạp quỹ nhóm'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _text,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(labelText: 'Số tiền (₫)', prefixIcon: const Icon(Icons.payments_outlined), errorText: _error),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final q in _quick)
                  ActionChip(
                    label: Text(q == widget.suggested.round() ? 'Phần của tôi ${Fmt.compact(q)}' : Fmt.compact(q)),
                    onPressed: () => setState(() => _set(q)),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng')),
        FilledButton(onPressed: _submit, child: const Text('Tạo mã QR')),
      ],
    );
  }
}

/// Mã VietQR để chuyển khoản nạp quỹ + nút giả lập ngân hàng báo đã nhận tiền (demo).
class _TopUpScreen extends StatefulWidget {
  final int groupId;
  final FundTransaction transaction;
  final PaymentInfo payment;
  const _TopUpScreen({required this.groupId, required this.transaction, required this.payment});

  @override
  State<_TopUpScreen> createState() => _TopUpScreenState();
}

class _TopUpScreenState extends State<_TopUpScreen> {
  bool _busy = false;

  Future<void> _simulate() async {
    setState(() => _busy = true);
    try {
      final balance = await GroupService().simulateTopUp(widget.groupId, widget.transaction.id);
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 64),
          title: const Text('Nạp quỹ thành công', textAlign: TextAlign.center),
          content: Text(
            'Đã cộng ${Fmt.money(widget.transaction.amount)} vào quỹ.\nSố dư quỹ: ${Fmt.money(balance)}',
            textAlign: TextAlign.center,
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Xong'))],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    if (await runAction(context, () => GroupService().cancelTopUp(widget.groupId, widget.transaction.id), success: 'Đã hủy lệnh nạp') &&
        mounted) {
      Navigator.pop(context, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payment;
    Widget row(String label, String value, {bool copy = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: TextStyle(color: AppColors.textSecondary)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          if (copy)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Sao chép',
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: value));
                showSnack(context, 'Đã sao chép');
              },
            ),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: const Text('Chuyển khoản nạp quỹ')),
      body: ResponsiveCenter(
        maxWidth: 520,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text('Quét mã bằng ứng dụng ngân hàng', style: TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.primary.withValues(alpha: 0.4), width: 2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: QrImageView(data: p.qrData, size: 220, backgroundColor: Colors.white),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      Fmt.money(p.amount),
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.accent),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (p.bankName != null) row('Ngân hàng', p.bankName!),
                    if (p.accountNo != null) row('Số tài khoản', p.accountNo!, copy: true),
                    if (p.accountName != null) row('Chủ tài khoản', p.accountName!),
                    row('Nội dung CK', p.content, copy: true),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: 'Giả lập đã chuyển khoản',
              icon: Icons.verified_rounded,
              color: AppColors.success,
              loading: _busy,
              onPressed: _simulate,
            ),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Chuyển khoản sau')),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.danger),
              onPressed: _cancel,
              child: const Text('Hủy lệnh nạp'),
            ),
            const SizedBox(height: 8),
            Text(
              'Đây là môi trường demo: nút "Giả lập" thay cho bước ngân hàng báo đã nhận tiền. Lệnh nạp chưa chuyển vẫn nằm trong Lịch sử quỹ.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textHint, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
