import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/network/realtime_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/models.dart';
import '../../../data/services/group_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common.dart';

/// Giải thích cách tính công nợ bằng ví dụ (dùng ở trang Công nợ và trang Thu chi).
Future<void> showDebtHelp(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (c) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.75,
    maxChildSize: 0.95,
    builder: (c, scroll) => ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        Text(
          'Công nợ được tính thế nào?',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.navy),
        ),
        const SizedBox(height: 12),
        _helpStep(
          '1',
          'Ai bỏ tiền ra (kể cả tiền góp quỹ) thì được ghi "đã trả hộ"',
          'Đặt đơn cho nhóm hoặc ghi một khoản chi (tiền điện, đi chợ...) mà bạn bỏ tiền ra, số đó là bạn đã trả hộ cả nhóm. '
          'Đơn trả bằng quỹ: tiền lấy từ phần góp quỹ của người đã nạp (chia theo tỷ lệ tiền mỗi người còn trong quỹ), '
          'nên người nạp được tính là đã trả hộ phần đó.',
        ),
        _helpStep(
          '2',
          'Mỗi người chịu phần của mình',
          'Đơn hàng của nhóm chia đều cho những người đang ở trong nhóm lúc đặt. Khoản tự ghi chia theo cách đã chọn: đều, theo số tiền, theo %, theo phần.',
        ),
        _helpStep(
          '3',
          'Chênh lệch = trả hộ − phần của mình',
          'Dương: nhóm còn nợ bạn (được nhận lại). Âm: bạn đang nợ. Cộng tất cả mọi người luôn bằng 0.',
        ),
        _helpStep(
          '4',
          'App gợi ý cách trả ít lần nhất',
          'Người nợ nhiều nhất trả cho người được nhận nhiều nhất, cứ thế cho đến hết, nên mỗi người chỉ phải chuyển khoản 1–2 lần.',
        ),
        _helpStep(
          '5',
          'Trả xong thì xác nhận',
          'Người nợ chuyển tiền rồi bấm "Tôi đã trả", người nhận bấm "Đã nhận" thì mới trừ nợ (tránh tự xóa nợ khi chưa trả). Người nhận tự bấm "Đã nhận tiền" thì trừ luôn.',
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.primarySoft, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Ví dụ phòng 3 người: An, Bình, Chi',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
              ),
              const SizedBox(height: 6),
              const Text(
                '• An trả tiền điện 300.000 ₫, chia đều → mỗi người chịu 100.000 ₫.\n'
                '• Bình trả đi chợ 90.000 ₫, chia đều → mỗi người chịu 30.000 ₫.\n\n'
                'An: trả hộ 300.000 − chịu 130.000 = được nhận lại 170.000 ₫\n'
                'Bình: trả hộ 90.000 − chịu 130.000 = nợ 40.000 ₫\n'
                'Chi: trả hộ 0 − chịu 130.000 = nợ 130.000 ₫\n\n'
                '→ Gợi ý: Chi trả An 130.000 ₫, Bình trả An 40.000 ₫. Xong!',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Rời nhóm hay vào lại: nợ cũ vẫn giữ đúng người, người mới vào không phải trả thay. Tiền nạp quỹ chưa dùng vẫn nằm trong quỹ, chưa tính vào công nợ.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      ],
    ),
  ),
);

Widget _helpStep(String n, String title, String body) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      CircleAvatar(
        radius: 13,
        backgroundColor: AppColors.primary,
        child: Text(n, style: const TextStyle(color: Colors.white, fontSize: 13)),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(body, style: TextStyle(color: AppColors.textSecondary)),
          ],
        ),
      ),
    ],
  ),
);

/// [MEMBER] Công nợ trong nhóm (tính từ trước đến nay), sắp theo "việc bạn cần làm":
/// 1. Khoản người khác báo đã trả, chờ bạn xác nhận.
/// 2. Bạn cần trả ai bao nhiêu (bấm "Tôi đã trả") / ai cần trả bạn (nhắc, hoặc ghi "Đã nhận tiền").
/// 3. Giữa các thành viên khác, chi tiết từng người, lịch sử trả nợ.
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
    _realtime = RealtimeService.instance.events.where((e) => e.touchesGroup(widget.groupId) || e.isNotification).listen((_) {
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

  /// Bạn trả nợ: nhập số tiền (mặc định đủ số gợi ý, trả bớt một phần cũng được) và ghi chú.
  Future<void> _pay(DebtTransfer t) async {
    final amount = TextEditingController(text: Fmt.money(t.amount).replaceAll(' ₫', ''));
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Trả ${t.toName}'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Chuyển khoản hoặc đưa tiền mặt cho ${t.toName} trước, rồi bấm "Đã chuyển". '
                '${t.toName} sẽ nhận thông báo và xác nhận để trừ nợ.',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration: const InputDecoration(labelText: 'Số tiền đã trả (₫)', helperText: 'Trả trước một phần cũng được'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Ghi chú (VD: chuyển khoản MB)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Đã chuyển')),
        ],
      ),
    );
    final value = Validators.parseNumber(amount.text);
    final n = note.text.trim();
    amount.dispose();
    note.dispose();
    if (ok != true || !mounted) return;
    await _act(
      () => _service.settle(widget.groupId, toUserId: t.toUserId, amount: value, note: n.isEmpty ? null : n),
      'Đã báo trả, chờ ${t.toName} xác nhận',
    );
  }

  /// Bạn được nhận: người kia đã đưa tiền mặt / chuyển khoản thì bạn ghi luôn, trừ nợ ngay.
  Future<void> _received(DebtTransfer t) async {
    final ok = await confirmDialog(
      context,
      title: 'Đã nhận tiền',
      message: 'Bạn đã nhận ${Fmt.money(t.amount)} từ ${t.fromName}? Nợ của ${t.fromName} sẽ được trừ ngay.',
    );
    if (!ok || !mounted) return;
    await _act(
      () => _service.settle(widget.groupId, fromUserId: t.fromUserId, toUserId: t.toUserId, amount: t.amount),
      'Đã ghi nhận ${t.fromName} trả ${Fmt.money(t.amount)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = context.read<AuthProvider>().user?.id ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Công nợ trong nhóm'),
        actions: [
          TextButton.icon(
            onPressed: () => showDebtHelp(context),
            icon: const Icon(Icons.help_outline_rounded),
            label: const Text('Cách tính?'),
          ),
          const HomeButton(),
        ],
      ),
      body: FutureBuilder<GroupDebts>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
          if (!snap.hasData) return const LoadingView();
          final d = snap.data!;
          final confirmForMe = d.settlements.where((s) => s.isPending && s.toUserId == me).toList();
          final waitingOthers = d.settlements.where((s) => s.isPending && s.fromUserId == me).toList();
          // Khoản đã báo trả nhưng chưa xác nhận thì trừ ra, chỉ hiện phần còn lại (tránh một khoản hiện hai lần)
          double pending(int from, int to) =>
              d.settlements.where((s) => s.isPending && s.fromUserId == from && s.toUserId == to).fold(0.0, (a, s) => a + s.amount);
          List<DebtTransfer> remaining(Iterable<DebtTransfer> list) => [
            for (final t in list)
              if (t.amount - pending(t.fromUserId, t.toUserId) >= 1)
                DebtTransfer(
                  fromUserId: t.fromUserId,
                  fromName: t.fromName,
                  toUserId: t.toUserId,
                  toName: t.toName,
                  amount: t.amount - pending(t.fromUserId, t.toUserId),
                ),
          ];
          final iPay = remaining(d.transfers.where((t) => t.fromUserId == me));
          final payMe = remaining(d.transfers.where((t) => t.toUserId == me));
          final others = d.transfers.where((t) => t.fromUserId != me && t.toUserId != me).toList();
          final nothingToDo = confirmForMe.isEmpty && iPay.isEmpty && payMe.isEmpty && waitingOthers.isEmpty;
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ResponsiveCenter(
              maxWidth: 860,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _summary(d, me),
                  if (confirmForMe.isNotEmpty) ...[
                    const SectionTitle('Cần bạn xác nhận'),
                    for (final s in confirmForMe)
                      _taskCard(
                        icon: Icons.mark_email_unread_rounded,
                        color: AppColors.accent,
                        title: '${s.fromName} báo đã trả bạn ${Fmt.money(s.amount)}',
                        subtitle:
                            'Bạn đã nhận được tiền chưa?${s.note != null ? ' · Ghi chú: ${s.note}' : ''} · ${Fmt.dateTime(s.createdAt)}',
                        actions: [
                          FilledButton.icon(
                            onPressed: () => _act(() => _service.confirmSettlement(widget.groupId, s.id), 'Đã xác nhận, nợ đã được trừ'),
                            icon: const Icon(Icons.check_rounded),
                            label: const Text('Đã nhận'),
                          ),
                          OutlinedButton(
                            onPressed: () =>
                                _act(() => _service.deleteSettlement(widget.groupId, s.id), 'Đã báo cho ${s.fromName} là chưa nhận'),
                            child: const Text('Chưa nhận'),
                          ),
                        ],
                      ),
                  ],
                  if (!nothingToDo) const SectionTitle('Việc của bạn'),
                  for (final t in iPay)
                    _taskCard(
                      icon: Icons.north_east_rounded,
                      color: AppColors.danger,
                      title: 'Bạn ${pending(me, t.toUserId) > 0 ? 'còn' : 'cần'} trả ${t.toName} ${Fmt.money(t.amount)}',
                      subtitle: 'Chuyển tiền xong thì bấm "Tôi đã trả" để ${t.toName} xác nhận',
                      actions: [
                        FilledButton.icon(
                          onPressed: () => _pay(t),
                          icon: const Icon(Icons.payments_rounded),
                          label: const Text('Tôi đã trả'),
                        ),
                      ],
                    ),
                  for (final s in waitingOthers)
                    _taskCard(
                      icon: Icons.hourglass_top_rounded,
                      color: AppColors.warning,
                      title: 'Đang chờ ${s.toName} xác nhận ${Fmt.money(s.amount)}',
                      subtitle: 'Bạn báo đã trả lúc ${Fmt.dateTime(s.createdAt)}',
                      actions: [
                        TextButton(
                          onPressed: () => _act(() => _service.deleteSettlement(widget.groupId, s.id), 'Đã hủy khoản báo trả'),
                          child: const Text('Hủy'),
                        ),
                      ],
                    ),
                  for (final t in payMe)
                    _taskCard(
                      icon: Icons.south_west_rounded,
                      color: AppColors.success,
                      title: '${t.fromName} ${pending(t.fromUserId, me) > 0 ? 'còn' : 'cần'} trả bạn ${Fmt.money(t.amount)}',
                      subtitle: 'Nhận tiền mặt / chuyển khoản rồi thì bấm "Đã nhận tiền" để trừ nợ ngay',
                      actions: [
                        FilledButton.tonal(onPressed: () => _received(t), child: const Text('Đã nhận tiền')),
                        OutlinedButton.icon(
                          onPressed: () => _act(() => _service.remind(widget.groupId, t.fromUserId), 'Đã gửi lời nhắc cho ${t.fromName}'),
                          icon: const Icon(Icons.notifications_active_outlined, size: 18),
                          label: const Text('Nhắc trả'),
                        ),
                      ],
                    ),
                  if (others.isNotEmpty) ...[
                    const SectionTitle('Giữa các thành viên khác'),
                    Card(
                      child: Column(
                        children: [
                          for (final t in others)
                            ListTile(
                              dense: true,
                              leading: const Icon(Icons.arrow_forward_rounded, color: AppColors.primary),
                              title: Text('${t.fromName} trả ${t.toName}'),
                              trailing: Text(Fmt.money(t.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Card(
                    child: ExpansionTile(
                      leading: const Icon(Icons.people_alt_outlined),
                      title: const Text('Chi tiết từng người', style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: const Text('Đã trả hộ bao nhiêu, phải chịu bao nhiêu'),
                      children: [for (final b in d.balances) _balanceTile(b, me)],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: ExpansionTile(
                      leading: const Icon(Icons.history_rounded),
                      title: const Text('Lịch sử trả nợ', style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(d.settlements.isEmpty ? 'Chưa có khoản trả nợ nào' : '${d.settlements.length} khoản gần nhất'),
                      children: [
                        for (final s in d.settlements)
                          ListTile(
                            dense: true,
                            leading: Icon(
                              s.isPending ? Icons.schedule_rounded : Icons.check_circle_rounded,
                              color: s.isPending ? AppColors.warning : AppColors.success,
                            ),
                            title: Text('${s.fromName} → ${s.toName}: ${Fmt.money(s.amount)}'),
                            subtitle: Text(
                              '${s.isPending ? 'Chờ xác nhận' : 'Đã xác nhận'} · ${Fmt.dateTime(s.createdAt)}'
                              '${s.note != null ? ' · ${s.note}' : ''}',
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Thẻ tóm tắt: bạn đang nợ / được nhận lại bao nhiêu, kèm giải thích một dòng.
  Widget _summary(GroupDebts d, int me) {
    final mine = d.balances.where((b) => b.userId == me).firstOrNull;
    final net = d.myNet;
    final (text, color, icon) = net.abs() < 1
        ? ('Bạn không nợ ai, cũng không ai nợ bạn', AppColors.success, Icons.verified_rounded)
        : net > 0
        ? ('Nhóm còn nợ bạn ${Fmt.money(net)}', AppColors.success, Icons.trending_up_rounded)
        : ('Bạn đang nợ ${Fmt.money(-net)}', AppColors.danger, Icons.trending_down_rounded);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: color),
                ),
              ),
            ],
          ),
          if (mine != null) ...[
            const SizedBox(height: 10),
            Text('Cách ra con số này (tính từ trước đến nay):', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 4),
            _line('+', 'Bạn đã trả hộ nhóm', mine.paid, 'đơn hàng, khoản chi, tiền góp quỹ đã dùng'),
            _line('−', 'Phần chi bạn phải chịu', mine.owed, null),
            if (mine.incomeShare > 0) _line('+', 'Phần tiền thu bạn được chia', mine.incomeShare, 'người giữ tiền thu phải đưa bạn'),
            if (mine.incomeHeld > 0) _line('−', 'Tiền thu bạn đang giữ', mine.incomeHeld, 'tiền chung, phải chia lại cho mọi người'),
            if (mine.settledOut > 0) _line('+', 'Bạn đã trả nợ', mine.settledOut, null),
            if (mine.settledIn > 0) _line('−', 'Bạn đã nhận trả nợ', mine.settledIn, null),
            const Divider(height: 14),
            _line('=', net.abs() < 1 ? 'Sòng phẳng' : (net > 0 ? 'Bạn được nhận lại' : 'Bạn còn nợ'), net.abs(), null, bold: true, color: color),
          ],
        ],
      ),
    );
  }

  /// Một dòng trong bảng cộng trừ: dấu, tên, số tiền, giải thích nhỏ.
  Widget _line(String sign, String label, double value, String? hint, {bool bold = false, Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 18,
          child: Text(sign, style: TextStyle(fontWeight: FontWeight.w800, color: color ?? AppColors.textSecondary)),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              text: label,
              style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: color),
              children: [
                if (hint != null)
                  TextSpan(
                    text: '  ($hint)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.textSecondary),
                  ),
              ],
            ),
          ),
        ),
        Text(
          Fmt.money(value),
          style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: color, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ],
    ),
  );

  Widget _taskCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required List<Widget> actions,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(subtitle, style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: actions),
          ],
        ),
      ),
    ),
  );

  Widget _balanceTile(DebtBalance b, int me) => ListTile(
    leading: UserAvatar(
      name: b.name,
      initials: b.name.trim().isEmpty ? '?' : b.name.trim().split(' ').last[0].toUpperCase(),
      url: b.avatarUrl,
    ),
    title: Text(
      b.userId == me ? '${b.name} (bạn)' : (b.isMember ? b.name : '${b.name} (đã rời nhóm)'),
      style: const TextStyle(fontWeight: FontWeight.w600),
    ),
    subtitle: Text(
      [
        'Trả hộ ${Fmt.money(b.paid)}',
        'chịu ${Fmt.money(b.owed)}',
        if (b.incomeHeld > 0) 'giữ tiền thu ${Fmt.money(b.incomeHeld)}',
        if (b.incomeShare > 0) 'được chia thu ${Fmt.money(b.incomeShare)}',
        if (b.settledOut > 0) 'đã trả nợ ${Fmt.money(b.settledOut)}',
        if (b.settledIn > 0) 'đã nhận ${Fmt.money(b.settledIn)}',
      ].join(' · '),
    ),
    trailing: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          b.net.abs() < 1 ? 'Sòng phẳng' : (b.net > 0 ? 'Được nhận lại' : 'Còn nợ'),
          style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
        if (b.net.abs() >= 1)
          Text(
            Fmt.money(b.net.abs()),
            style: TextStyle(fontWeight: FontWeight.w800, color: b.net > 0 ? AppColors.success : AppColors.danger),
          ),
      ],
    ),
  );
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
      appBar: AppBar(actions: const [HomeButton()], title: const Text('Nhật ký nhóm')),
      body: _error != null && _items.isEmpty
          ? ErrorView(error: _error!, onRetry: _more)
          : _items.isEmpty && _loading
          ? const LoadingView()
          : _items.isEmpty
          ? const EmptyView(icon: Icons.history_rounded, title: 'Chưa có hoạt động nào')
          : ResponsiveCenter(
              maxWidth: 760,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Column(
                      children: [
                        for (var i = 0; i < _items.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 72),
                          ListTile(
                            leading: UserAvatar(
                              name: _items[i].userName,
                              initials: _items[i].userName.trim().isEmpty
                                  ? '?'
                                  : _items[i].userName.trim().split(' ').last[0].toUpperCase(),
                              url: _items[i].avatarUrl,
                              radius: 18,
                            ),
                            title: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: _items[i].userName,
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  TextSpan(text: ' ${_items[i].action}'),
                                ],
                              ),
                            ),
                            subtitle: Text(Fmt.dateTime(_items[i].createdAt)),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_page < _totalPages)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Center(
                        child: OutlinedButton(onPressed: _loading ? null : _more, child: Text(_loading ? 'Đang tải...' : 'Xem thêm')),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
