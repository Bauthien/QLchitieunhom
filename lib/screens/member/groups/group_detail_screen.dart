import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/network/realtime_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/models.dart';
import '../../../data/services/group_service.dart';
import '../../../widgets/common.dart';
import '../../../widgets/pagination_bar.dart';
import '../../shared/order_detail_screen.dart';
import '../orders/my_orders_screen.dart';
import '../friends/friends_screen.dart';
import 'group_fund_screen.dart';

/// [MEMBER] Chi tiết nhóm: thống kê chi tiêu theo tháng, theo danh mục (biểu đồ),
/// theo thành viên (ai đã chi bao nhiêu, cần đóng thêm/được nhận lại bao nhiêu).
class GroupDetailScreen extends StatefulWidget {
  final int groupId;
  const GroupDetailScreen({super.key, required this.groupId});

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  final _service = GroupService();
  late Future<GroupDetail> _future;
  late Future<Paged<Order>> _orders;
  GroupFund? _fund;
  int _orderPage = 1;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  StreamSubscription<RealtimeEvent>? _realtime;

  @override
  void initState() {
    super.initState();
    _load();
    // Realtime: thành viên khác đặt hàng cho nhóm, nạp quỹ, trưởng nhóm đổi ngân sách... thì trang tự cập nhật
    RealtimeService.instance.watchGroup(widget.groupId);
    _realtime = RealtimeService.instance.events.where((e) => e.touchesGroup(widget.groupId)).listen((_) {
      if (mounted) setState(_load);
    });
  }

  @override
  void dispose() {
    _realtime?.cancel();
    super.dispose();
  }

  void _load() {
    _future = _service.detail(widget.groupId, month: _month.month, year: _month.year);
    _loadOrders();
    _service.fund(widget.groupId, page: 1).then((f) {
      if (mounted) setState(() => _fund = f);
    }).catchError((_) {});
  }

  /// Thêm bạn bè thẳng vào nhóm (không cần gửi mã mời).
  Future<void> _addFriends(GroupDetail g) async {
    final ids = await pickFriendsForGroup(context, memberIds: g.members.map((m) => m.userId).toSet());
    if (ids == null || ids.isEmpty || !mounted) return;
    try {
      final msg = await _service.addMembers(widget.groupId, ids);
      if (!mounted) return;
      showSnack(context, msg);
      setState(_load);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    }
  }

  Future<void> _openFund() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => GroupFundScreen(groupId: widget.groupId)));
    if (mounted) setState(_load);
  }

  Widget _fundCard(GroupDetail g) => FundSummaryCard(
        balance: _fund?.balance ?? g.fundBalance,
        contributed: _fund?.contributedThisMonth ?? 0,
        target: _fund?.monthlyTarget ?? g.monthlyBudget,
        onOpen: _openFund,
        onTopUp: () async {
          if (await GroupFundScreen.startTopUp(context, groupId: widget.groupId, suggested: _fund?.sharePerMember ?? 0) && mounted) {
            setState(_load);
          }
        },
      );

  void _loadOrders() =>
      _orders = _service.orders(widget.groupId, month: _month.month, year: _month.year, page: _orderPage);

  void _changeMonth(int delta) => setState(() {
        _month = DateTime(_month.year, _month.month + delta);
        _orderPage = 1;
        _load();
      });

  /// Trưởng nhóm sửa tên, mô tả, ngân sách tháng (tăng hoặc giảm) sau khi đã tạo nhóm.
  Future<void> _editGroup(GroupDetail g) async {
    final form = GlobalKey<FormState>();
    final name = TextEditingController(text: g.name);
    final desc = TextEditingController(text: g.description ?? '');
    final budget = TextEditingController(text: g.monthlyBudget > 0 ? Fmt.money(g.monthlyBudget).replaceAll(' ₫', '') : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Sửa thông tin nhóm'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: form,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(controller: name, validator: (v) => Validators.required(v, 'tên nhóm'), decoration: const InputDecoration(labelText: 'Tên nhóm')),
              const SizedBox(height: 12),
              TextFormField(controller: desc, decoration: const InputDecoration(labelText: 'Mô tả')),
              const SizedBox(height: 12),
              TextFormField(
                controller: budget,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Ngân sách / tháng (đ)', hintText: 'Để trống hoặc 0 nếu không giới hạn'),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')),
          FilledButton(
            onPressed: () async {
              if (!form.currentState!.validate()) return;
              final done = await runAction(
                c,
                () => _service.update(g.id,
                    name: name.text.trim(), description: desc.text.trim(), monthlyBudget: Validators.parseNumber(budget.text)),
                success: 'Đã cập nhật nhóm',
              );
              if (done && c.mounted) Navigator.pop(c, true);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) setState(_load);
  }

  Future<void> _leaveOrDelete(GroupDetail g) async {
    final ok = await confirmDialog(
      context,
      title: g.isOwner ? 'Xóa nhóm' : 'Rời nhóm',
      message: g.isOwner
          ? 'Xóa nhóm "${g.name}"? Các đơn hàng vẫn được giữ nhưng không còn thuộc nhóm.'
          : 'Bạn có chắc muốn rời nhóm "${g.name}"?',
      confirmText: g.isOwner ? 'Xóa nhóm' : 'Rời nhóm',
      danger: true,
    );
    if (!ok || !mounted) return;
    final done = await runAction(context, () => g.isOwner ? _service.delete(g.id) : _service.leave(g.id),
        success: g.isOwner ? 'Đã xóa nhóm' : 'Đã rời nhóm');
    if (done && mounted) Navigator.pop(context);
  }

  Future<void> _removeMember(GroupDetail g, GroupMemberStat m) async {
    final ok = await confirmDialog(context, title: 'Xóa thành viên', message: 'Xóa ${m.name} khỏi nhóm?', confirmText: 'Xóa', danger: true);
    if (!ok || !mounted) return;
    if (await runAction(context, () => _service.removeMember(g.id, m.userId), success: 'Đã xóa thành viên')) setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<GroupDetail>(
      future: _future,
      builder: (context, snap) {
        final g = snap.data;
        return Scaffold(
          appBar: AppBar(
            title: Text(g?.name ?? 'Nhóm'),
            actions: [
              if (g != null)
                PopupMenuButton<String>(
                  onSelected: (v) => switch (v) {
                    'edit' => _editGroup(g),
                    'friends' => _addFriends(g),
                    _ => _leaveOrDelete(g),
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'friends',
                      child: Row(children: [Icon(Icons.group_add_rounded, color: AppColors.primary), SizedBox(width: 8), Text('Thêm bạn vào nhóm')]),
                    ),
                    if (g.isOwner)
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(children: [Icon(Icons.edit_rounded, color: AppColors.primary), SizedBox(width: 8), Text('Sửa nhóm, ngân sách')]),
                      ),
                    PopupMenuItem(
                      value: 'x',
                      child: Row(children: [
                        Icon(g.isOwner ? Icons.delete_outline : Icons.logout, color: AppColors.danger),
                        const SizedBox(width: 8),
                        Text(g.isOwner ? 'Xóa nhóm' : 'Rời nhóm', style: const TextStyle(color: AppColors.danger)),
                      ]),
                    ),
                  ],
                ),
            ],
          ),
          body: snap.hasError
              ? ErrorView(error: snap.error!, onRetry: () => setState(_load))
              : g == null
                  ? const LoadingView()
                  : RefreshIndicator(
                      onRefresh: () async => setState(_load),
                      child: ResponsiveCenter(
                        maxWidth: 960,
                        child: ListView(padding: const EdgeInsets.all(16), children: [
                          _inviteCard(g),
                          const SizedBox(height: 12),
                          _fundCard(g),
                          const SizedBox(height: 12),
                          _monthPicker(),
                          const SizedBox(height: 12),
                          _summary(g),
                          if (g.monthly.isNotEmpty) ...[const SizedBox(height: 12), _monthlyChart(g)],
                          if (g.byCategory.isNotEmpty) ...[const SizedBox(height: 12), _chart(g)],
                          SectionTitle('Thành viên (${g.members.length})', actionText: '+ Thêm bạn', onAction: () => _addFriends(g)),
                          Card(
                            child: Column(children: [
                              for (var i = 0; i < g.members.length; i++) ...[
                                if (i > 0) const Divider(indent: 16, endIndent: 16),
                                _memberTile(g, g.members[i]),
                              ],
                            ]),
                          ),
                          _ordersSection(),
                          const SizedBox(height: 16),
                        ]),
                      ),
                    ),
        );
      },
    );
  }

  Widget _inviteCard(GroupDetail g) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(gradient: AppColors.headerGradient, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (g.description?.isNotEmpty == true)
                Text(g.description!, style: TextStyle(color: Colors.white.withValues(alpha: 0.9))),
              const SizedBox(height: 6),
              const Text('Mã mời thành viên', style: TextStyle(color: Colors.white70, fontSize: 12)),
              Text(g.inviteCode, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 3)),
            ]),
          ),
          IconButton.filledTonal(
            tooltip: 'Sao chép mã mời',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: g.inviteCode));
              showSnack(context, 'Đã sao chép mã mời ${g.inviteCode}');
            },
            icon: const Icon(Icons.copy_rounded),
          ),
        ]),
      );

  Widget _monthPicker() {
    final now = DateTime.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    return Row(children: [
      IconButton.outlined(onPressed: () => _changeMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
      Expanded(
        child: Text('Tháng ${_month.month}/${_month.year}',
            textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy)),
      ),
      IconButton.outlined(onPressed: isCurrent ? null : () => _changeMonth(1), icon: const Icon(Icons.chevron_right_rounded)),
    ]);
  }

  Widget _summary(GroupDetail g) {
    final ratio = g.monthlyBudget > 0 ? g.totalSpent / g.monthlyBudget : 0.0;
    Widget stat(String label, String value, IconData icon, Color color) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, color: color),
                const SizedBox(height: 8),
                Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy)),
                Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              ]),
            ),
          ),
        );
    return Column(children: [
      Row(children: [
        stat('Tổng chi tiêu', Fmt.money(g.totalSpent), Icons.account_balance_wallet_rounded, AppColors.primary),
        const SizedBox(width: 10),
        stat('Mỗi người', Fmt.money(g.sharePerMember), Icons.person_rounded, AppColors.accent),
      ]),
      if (g.monthlyBudget > 0) ...[
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Text('Ngân sách tháng', style: TextStyle(fontWeight: FontWeight.w600)),
                const Spacer(),
                Text('${(ratio * 100).toStringAsFixed(0)}%',
                    style: TextStyle(fontWeight: FontWeight.w800, color: ratio > 1 ? AppColors.danger : AppColors.primaryDark)),
              ]),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: ratio.clamp(0.0, 1.0),
                  minHeight: 10,
                  backgroundColor: AppColors.primarySoft,
                  color: ratio > 1 ? AppColors.danger : (ratio > 0.8 ? AppColors.warning : AppColors.primary),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                ratio > 1
                    ? 'Đã vượt ngân sách ${Fmt.money(g.totalSpent - g.monthlyBudget)}'
                    : 'Còn lại ${Fmt.money(g.monthlyBudget - g.totalSpent)} / ${Fmt.money(g.monthlyBudget)}',
                style: TextStyle(color: ratio > 1 ? AppColors.danger : AppColors.textSecondary, fontSize: 12),
              ),
            ]),
          ),
        ),
      ],
    ]);
  }

  /// Đơn hàng của nhóm: mới nhất trước, 10 đơn mỗi trang.
  Widget _ordersSection() => FutureBuilder<Paged<Order>>(
        future: _orders,
        builder: (context, snap) {
          final data = snap.data;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle('Đơn hàng của nhóm (${data?.totalItems ?? 0})'),
            if (snap.hasError)
              ErrorView(error: snap.error!, onRetry: () => setState(_loadOrders))
            else if (data == null)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (data.items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Chưa có đơn hàng nào trong tháng. Khi đặt hàng, chọn nhóm ở mục "Tính vào chi tiêu nhóm".',
                    textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
              )
            else ...[
              for (final o in data.items) ...[
                OrderCard(
                  order: o,
                  showCustomer: true,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: o.id))),
                ),
                const SizedBox(height: 10),
              ],
              if (data.totalPages > 1)
                PaginationBar(
                  page: data.page,
                  totalPages: data.totalPages,
                  totalItems: data.totalItems,
                  onPageChanged: (p) => setState(() {
                    _orderPage = p;
                    _loadOrders();
                  }),
                ),
            ],
          ]);
        },
      );

  /// Biểu đồ cột: tổng chi của nhóm trong 6 tháng gần nhất, cột tháng đang xem tô đậm.
  Widget _monthlyChart(GroupDetail g) {
    final maxY = g.monthly.fold<double>(0, (m, e) => e.total > m ? e.total : m);
    final top = [maxY, g.monthlyBudget].reduce((a, b) => a > b ? a : b);
    // Chia trục thành khoảng 5 mốc tròn (1, 2, 5 x 10^n) và làm tròn đỉnh lên mốc kế tiếp.
    double step = 100000;
    for (final s in [100000.0, 200000.0, 500000.0, 1000000.0, 2000000.0, 5000000.0, 10000000.0, 20000000.0, 50000000.0]) {
      step = s;
      if (top * 1.1 / s <= 6) break;
    }
    final axisTop = top == 0 ? step * 5 : ((top * 1.1) / step).ceil() * step;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Chi tiêu 6 tháng gần nhất', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
          if (g.monthlyBudget > 0)
            Text('Đường kẻ cam là ngân sách ${Fmt.money(g.monthlyBudget)}/tháng',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          SizedBox(
            height: 190,
            child: BarChart(BarChartData(
              maxY: axisTop,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: step,
                getDrawingHorizontalLine: (_) => const FlLine(color: AppColors.border, strokeWidth: 1),
              ),
              extraLinesData: ExtraLinesData(horizontalLines: [
                if (g.monthlyBudget > 0)
                  HorizontalLine(y: g.monthlyBudget, color: AppColors.accent, strokeWidth: 2, dashArray: [6, 4]),
              ]),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => AppColors.navy,
                  getTooltipItem: (group, _, rod, _) => BarTooltipItem(Fmt.money(rod.toY),
                      const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12)),
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    interval: step,
                    getTitlesWidget: (v, meta) => Text(Fmt.compact(v), style: const TextStyle(fontSize: 10, color: AppColors.textSecondary)),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (v, _) {
                      final m = g.monthly[v.toInt()];
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('T${m.month}/${m.year % 100}', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < g.monthly.length; i++)
                  BarChartGroupData(x: i, barRods: [
                    BarChartRodData(
                      toY: g.monthly[i].total,
                      width: 24,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                      color: g.monthly[i].month == g.month && g.monthly[i].year == g.year
                          ? AppColors.primaryDark
                          : AppColors.primary.withValues(alpha: 0.45),
                    ),
                  ]),
              ],
            )),
          ),
        ]),
      ),
    );
  }

  Widget _chart(GroupDetail g) {
    final total = g.byCategory.fold<double>(0, (s, e) => s + e.value);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Chi tiêu theo danh mục', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
          const SizedBox(height: 12),
          Row(children: [
            SizedBox(
              width: 150,
              height: 150,
              child: PieChart(PieChartData(
                sectionsSpace: 2,
                centerSpaceRadius: 34,
                sections: [
                  for (var i = 0; i < g.byCategory.length; i++)
                    PieChartSectionData(
                      value: g.byCategory[i].value,
                      color: AppColors.palette[i % AppColors.palette.length],
                      radius: 38,
                      title: '${(g.byCategory[i].value / total * 100).toStringAsFixed(0)}%',
                      titleStyle: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                ],
              )),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(children: [
                for (var i = 0; i < g.byCategory.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Container(width: 12, height: 12, decoration: BoxDecoration(color: AppColors.palette[i % AppColors.palette.length], borderRadius: BorderRadius.circular(3))),
                      const SizedBox(width: 8),
                      Expanded(child: Text(g.byCategory[i].key, overflow: TextOverflow.ellipsis)),
                      Text(Fmt.money(g.byCategory[i].value), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    ]),
                  ),
              ]),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _memberTile(GroupDetail g, GroupMemberStat m) {
    final positive = m.balance >= 0;
    return ListTile(
      leading: UserAvatar(name: m.name, initials: m.name.trim().isEmpty ? '?' : m.name.trim().split(' ').last[0].toUpperCase()),
      title: Row(children: [
        Flexible(child: Text(m.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
        if (m.isOwner) ...[const SizedBox(width: 6), const Icon(Icons.star_rounded, color: AppColors.accent, size: 18)],
      ]),
      subtitle: Text('Đã chi ${Fmt.money(m.paid)} · ${m.orderCount} đơn'),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(positive ? 'Được nhận lại' : 'Cần đóng thêm', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          Text(Fmt.money(m.balance.abs()),
              style: TextStyle(fontWeight: FontWeight.w800, color: positive ? AppColors.success : AppColors.danger)),
        ]),
        if (g.isOwner && !m.isOwner)
          IconButton(
            tooltip: 'Xóa khỏi nhóm',
            icon: const Icon(Icons.person_remove_outlined, color: AppColors.danger),
            onPressed: () => _removeMember(g, m),
          ),
      ]),
    );
  }
}
