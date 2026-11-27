import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/services/group_service.dart';
import '../../../widgets/common.dart';
import '../../shared/order_detail_screen.dart';
import '../orders/my_orders_screen.dart';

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
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _future = _service.detail(widget.groupId, month: _month.month, year: _month.year);

  void _changeMonth(int delta) => setState(() {
        _month = DateTime(_month.year, _month.month + delta);
        _load();
      });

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
                  onSelected: (_) => _leaveOrDelete(g),
                  itemBuilder: (_) => [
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
                          _monthPicker(),
                          const SizedBox(height: 12),
                          _summary(g),
                          if (g.byCategory.isNotEmpty) ...[const SizedBox(height: 12), _chart(g)],
                          SectionTitle('Thành viên (${g.members.length})'),
                          Card(
                            child: Column(children: [
                              for (var i = 0; i < g.members.length; i++) ...[
                                if (i > 0) const Divider(indent: 16, endIndent: 16),
                                _memberTile(g, g.members[i]),
                              ],
                            ]),
                          ),
                          SectionTitle('Đơn hàng của nhóm (${g.orders.length})'),
                          if (g.orders.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text('Chưa có đơn hàng nào trong tháng. Khi đặt hàng, chọn nhóm ở mục "Tính vào chi tiêu nhóm".',
                                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
                            ),
                          for (final o in g.orders) ...[
                            OrderCard(
                              order: o,
                              showCustomer: true,
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: o.id))),
                            ),
                            const SizedBox(height: 10),
                          ],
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
