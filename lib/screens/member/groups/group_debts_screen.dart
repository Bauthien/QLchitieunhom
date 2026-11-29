import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/realtime_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/services/group_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common.dart';

/// [MEMBER] Công nợ trong nhóm (tính từ trước đến nay):
/// - Mỗi người đã trả hộ bao nhiêu, phải chịu bao nhiêu, còn nợ / được nhận lại bao nhiêu.
/// - Gợi ý trả nợ ít lần chuyển khoản nhất.
/// - Người nợ bấm "Tôi đã trả" -> người nhận xác nhận. Người nhận bấm "Đã nhận" thì trừ nợ luôn.
class GroupDebtsScreen extends StatefulWidget {
  final int groupId;
  const GroupDebtsScreen({super.key, required this.groupId});

  @override
  State<GroupDebtsScreen> createState() => _GroupDebtsScreenState();
}

class _GroupDebtsScreenState extends State<GroupDebtsScreen> {
  final _service = GroupService();
  late Future<GroupDebts> _future;
  StreamSubscription<RealtimeEvent>? _realtime;

  @override
  void initState() {
    super.initState();
    _future = _service.debts(widget.groupId);
    _realtime = RealtimeService.instance.events.where((e) => e.touchesGroup(widget.groupId)).listen((_) {
      if (mounted) _reload();
    });
  }

  @override
  void dispose() {
    _realtime?.cancel();
    super.dispose();
  }

  void _reload() => setState(() => _future = _service.debts(widget.groupId));

  Future<void> _act(Future<Object?> Function() action, String? success) async {
    if (await runAction(context, () async => await action(), success: success) && mounted) _reload();
  }

  Future<void> _settle(DebtTransfer t, int me) async {
    final iPay = t.fromUserId == me;
    final ok = await confirmDialog(context,
        title: iPay ? 'Báo đã trả' : 'Xác nhận đã nhận',
        message: iPay
            ? 'Bạn đã chuyển ${Fmt.money(t.amount)} cho ${t.toName}? ${t.toName} sẽ xác nhận để trừ nợ.'
            : 'Bạn đã nhận ${Fmt.money(t.amount)} từ ${t.fromName}? Nợ được trừ ngay.');
    if (!ok || !mounted) return;
    await _act(
      () => _service.settle(widget.groupId, fromUserId: iPay ? null : t.fromUserId, toUserId: t.toUserId, amount: t.amount),
      iPay ? 'Đã báo trả, chờ ${t.toName} xác nhận' : 'Đã ghi nhận khoản trả nợ',
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = context.read<AuthProvider>().user?.id ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Công nợ trong nhóm')),
      body: FutureBuilder<GroupDebts>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
          if (!snap.hasData) return const LoadingView();
          final d = snap.data!;
          final pendingForMe = d.settlements.where((s) => s.isPending && s.toUserId == me).toList();
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ResponsiveCenter(
              maxWidth: 860,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                _summary(d.myNet),
                if (pendingForMe.isNotEmpty) ...[
                  const SectionTitle('Cần bạn xác nhận'),
                  Card(
                    child: Column(children: [
                      for (final s in pendingForMe)
                        ListTile(
                          leading: CircleAvatar(backgroundColor: AppColors.accentSoft, child: Icon(Icons.payments_rounded, color: AppColors.accent)),
                          title: Text('${s.fromName} báo đã trả bạn ${Fmt.money(s.amount)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(Fmt.dateTime(s.createdAt)),
                          trailing: Wrap(spacing: 6, children: [
                            FilledButton(
                                onPressed: () => _act(() => _service.confirmSettlement(widget.groupId, s.id), 'Đã xác nhận'),
                                child: const Text('Đã nhận')),
                            OutlinedButton(
                                onPressed: () => _act(() => _service.deleteSettlement(widget.groupId, s.id), 'Đã từ chối'),
                                child: const Text('Chưa nhận')),
                          ]),
                        ),
                    ]),
                  ),
                ],
                const SectionTitle('Gợi ý trả nợ'),
                if (d.transfers.isEmpty)
                  const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('Mọi người đã sòng phẳng, không ai nợ ai.', textAlign: TextAlign.center)))
                else
                  Card(
                    child: Column(children: [
                      for (final t in d.transfers)
                        ListTile(
                          leading: const Icon(Icons.arrow_forward_rounded, color: AppColors.primary),
                          title: Text.rich(TextSpan(children: [
                            TextSpan(text: t.fromUserId == me ? 'Bạn' : t.fromName, style: const TextStyle(fontWeight: FontWeight.w700)),
                            const TextSpan(text: ' trả '),
                            TextSpan(text: t.toUserId == me ? 'bạn' : t.toName, style: const TextStyle(fontWeight: FontWeight.w700)),
                          ])),
                          subtitle: Text(Fmt.money(t.amount), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.accent)),
                          trailing: t.fromUserId == me
                              ? FilledButton(onPressed: () => _settle(t, me), child: const Text('Tôi đã trả'))
                              : t.toUserId == me
                                  ? OutlinedButton(onPressed: () => _settle(t, me), child: const Text('Đã nhận'))
                                  : null,
                        ),
                    ]),
                  ),
                const SectionTitle('Từng thành viên'),
                Card(
                  child: Column(children: [
                    for (final b in d.balances)
                      ListTile(
                        leading: UserAvatar(
                            name: b.name, initials: b.name.trim().isEmpty ? '?' : b.name.trim().split(' ').last[0].toUpperCase(), url: b.avatarUrl),
                        title: Text(b.userId == me ? '${b.name} (bạn)' : b.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('Đã trả hộ ${Fmt.money(b.paid)} · phải chịu ${Fmt.money(b.owed)}'),
                        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(b.net.abs() < 1 ? 'Sòng phẳng' : (b.net > 0 ? 'Được nhận lại' : 'Còn nợ'),
                              style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                          if (b.net.abs() >= 1)
                            Text(Fmt.money(b.net.abs()),
                                style: TextStyle(fontWeight: FontWeight.w800, color: b.net > 0 ? AppColors.success : AppColors.danger)),
                        ]),
                      ),
                  ]),
                ),
                const SectionTitle('Lịch sử trả nợ'),
                if (d.settlements.isEmpty)
                  const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('Chưa có khoản trả nợ nào', textAlign: TextAlign.center)))
                else
                  Card(
                    child: Column(children: [
                      for (final s in d.settlements)
                        ListTile(
                          dense: true,
                          leading: Icon(s.isPending ? Icons.schedule_rounded : Icons.check_circle_rounded,
                              color: s.isPending ? AppColors.warning : AppColors.success),
                          title: Text('${s.fromName} → ${s.toName}: ${Fmt.money(s.amount)}'),
                          subtitle: Text('${s.isPending ? 'Chờ xác nhận' : 'Đã xác nhận'} · ${Fmt.dateTime(s.createdAt)}'),
                          trailing: s.isPending && s.fromUserId == me
                              ? TextButton(
                                  onPressed: () => _act(() => _service.deleteSettlement(widget.groupId, s.id), 'Đã hủy'),
                                  child: const Text('Hủy'))
                              : null,
                        ),
                    ]),
                  ),
                const SizedBox(height: 12),
                Text(
                  'Cách tính: đơn hàng của nhóm (trừ đơn trả bằng quỹ) chia đều cho thành viên; khoản tự ghi chia theo cách đã chọn; '
                  'khoản trả nợ đã xác nhận được trừ ra.',
                  style: TextStyle(color: AppColors.textHint, fontSize: 12),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _summary(double net) {
    final (text, color, icon) = net.abs() < 1
        ? ('Bạn không nợ ai và cũng không ai nợ bạn', AppColors.success, Icons.verified_rounded)
        : net > 0
            ? ('Nhóm còn nợ bạn ${Fmt.money(net)}', AppColors.success, Icons.trending_up_rounded)
            : ('Bạn đang nợ ${Fmt.money(-net)}', AppColors.danger, Icons.trending_down_rounded);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(icon, color: color, size: 36),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: color))),
      ]),
    );
  }
}

/// [MEMBER] Nhật ký hoạt động của nhóm: ai làm gì, lúc nào.
class GroupActivityScreen extends StatefulWidget {
  final int groupId;
  const GroupActivityScreen({super.key, required this.groupId});

  @override
  State<GroupActivityScreen> createState() => _GroupActivityScreenState();
}

class _GroupActivityScreenState extends State<GroupActivityScreen> {
  final _items = <GroupActivityItem>[];
  int _page = 0;
  int _totalPages = 1;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _more();
  }

  Future<void> _more() async {
    if (_loading || _page >= _totalPages) return;
    setState(() => _loading = true);
    try {
      final p = await GroupService().activities(widget.groupId, page: _page + 1);
      setState(() {
        _items.addAll(p.items);
        _page = p.page;
        _totalPages = p.totalPages;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nhật ký nhóm')),
      body: _error != null && _items.isEmpty
          ? ErrorView(error: _error!, onRetry: _more)
          : _items.isEmpty && _loading
              ? const LoadingView()
              : _items.isEmpty
                  ? const EmptyView(icon: Icons.history_rounded, title: 'Chưa có hoạt động nào')
                  : ResponsiveCenter(
                      maxWidth: 760,
                      child: ListView(padding: const EdgeInsets.all(16), children: [
                        Card(
                          child: Column(children: [
                            for (var i = 0; i < _items.length; i++) ...[
                              if (i > 0) const Divider(height: 1, indent: 72),
                              ListTile(
                                leading: UserAvatar(
                                  name: _items[i].userName,
                                  initials: _items[i].userName.trim().isEmpty ? '?' : _items[i].userName.trim().split(' ').last[0].toUpperCase(),
                                  url: _items[i].avatarUrl,
                                  radius: 18,
                                ),
                                title: Text.rich(TextSpan(children: [
                                  TextSpan(text: _items[i].userName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  TextSpan(text: ' ${_items[i].action}'),
                                ])),
                                subtitle: Text(Fmt.dateTime(_items[i].createdAt)),
                              ),
                            ],
                          ]),
                        ),
                        if (_page < _totalPages)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Center(
                              child: OutlinedButton(onPressed: _loading ? null : _more, child: Text(_loading ? 'Đang tải...' : 'Xem thêm')),
                            ),
                          ),
                      ]),
                    ),
    );
  }
}
