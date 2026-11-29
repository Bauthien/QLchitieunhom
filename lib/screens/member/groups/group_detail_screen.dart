import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/config/api_config.dart';
import '../../../core/network/realtime_service.dart';
import '../../../core/web/web_nav.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../providers/auth_provider.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/models.dart';
import '../../../data/services/group_service.dart';
import '../../../widgets/common.dart';
import '../../../widgets/pagination_bar.dart';
import '../../shared/order_detail_screen.dart';
import '../orders/my_orders_screen.dart';
import '../friends/friends_screen.dart';
import 'group_debts_screen.dart';
import 'group_expenses_screen.dart';
import 'group_fund_screen.dart';
import 'group_stats_screen.dart';
import '../../../data/services/notification_service.dart';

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
  List<AppNotification> _news = [];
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
    _service
        .fund(widget.groupId, page: 1)
        .then((f) {
          if (mounted) setState(() => _fund = f);
        })
        .catchError((_) {});
    // Thông báo mới nhất của nhóm này (ngân sách, khoản chi, nạp quỹ...)
    NotificationApi()
        .list(groupId: widget.groupId, pageSize: 3)
        .then((p) {
          if (mounted) setState(() => _news = p.items);
        })
        .catchError((_) {});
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

  void _loadOrders() => _orders = _service.orders(widget.groupId, month: _month.month, year: _month.year, page: _orderPage);

  void _changeMonth(int delta) => setState(() {
    _month = DateTime(_month.year, _month.month + delta);
    _orderPage = 1;
    _load();
  });

  /// Trưởng / phó nhóm sửa tên, mô tả, ngân sách tháng / tuần, thời gian hoạt động.
  Future<void> _editGroup(GroupDetail g) async {
    final form = GlobalKey<FormState>();
    final name = TextEditingController(text: g.name);
    final desc = TextEditingController(text: g.description ?? '');
    String money(double v) => v > 0 ? Fmt.money(v).replaceAll(' ₫', '') : '';
    final budget = TextEditingController(text: money(g.monthlyBudget));
    final weekly = TextEditingController(text: money(g.weeklyBudget));
    DateTime? start = g.startDate, end = g.endDate;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setLocal) {
          Future<void> pick(bool isStart) async {
            final d = await showDatePicker(
              context: c,
              initialDate: (isStart ? start : end) ?? DateTime.now(),
              firstDate: DateTime(2020),
              lastDate: DateTime(2035),
            );
            if (d != null) setLocal(() => isStart ? start = d : end = d);
          }

          Widget dateBox(String label, DateTime? v, bool isStart) => Expanded(
            child: InkWell(
              onTap: () => pick(isStart),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: label,
                  suffixIcon: v == null
                      ? const Icon(Icons.event_outlined)
                      : IconButton(icon: const Icon(Icons.clear), onPressed: () => setLocal(() => isStart ? start = null : end = null)),
                ),
                child: Text(v == null ? 'Không đặt' : Fmt.date(v)),
              ),
            ),
          );
          return AlertDialog(
            title: const Text('Sửa thông tin nhóm'),
            content: SizedBox(
              width: 460,
              child: Form(
                key: form,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: name,
                        validator: (v) => Validators.required(v, 'tên nhóm'),
                        decoration: const InputDecoration(labelText: 'Tên nhóm'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: desc,
                        decoration: const InputDecoration(labelText: 'Mô tả'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: budget,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Ngân sách / tháng (đ)', hintText: 'Để trống nếu không giới hạn'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: weekly,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Ngân sách / tuần (đ)', hintText: 'Để trống nếu không đặt'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [dateBox('Ngày bắt đầu', start, true), const SizedBox(width: 10), dateBox('Ngày kết thúc', end, false)],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')),
              FilledButton(
                onPressed: () async {
                  if (!form.currentState!.validate()) return;
                  final done = await runAction(
                    c,
                    () => _service.update(
                      g.id,
                      name: name.text.trim(),
                      description: desc.text.trim(),
                      monthlyBudget: Validators.parseNumber(budget.text),
                      weeklyBudget: Validators.parseNumber(weekly.text),
                      startDate: start,
                      endDate: end,
                    ),
                    success: 'Đã cập nhật nhóm',
                  );
                  if (done && c.mounted) Navigator.pop(c, true);
                },
                child: const Text('Lưu'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true && mounted) setState(_load);
  }

  /// Ngân sách từng danh mục mỗi tháng: vượt 80% / 100% thì cả nhóm nhận cảnh báo.
  Future<void> _editCategoryBudgets(GroupDetail g) async {
    const cats = [
      'Thực phẩm',
      'Đồ uống',
      'Đồ dùng sinh hoạt',
      'Văn phòng phẩm',
      'Thiết bị điện tử',
      'Dịch vụ & Vé',
      'Ăn uống',
      'Điện nước',
      'Tiền nhà',
      'Đi lại',
      'Giải trí',
      'Học tập',
      'Sinh hoạt',
      'Khác',
    ];
    final current = {for (final c in g.categoryBudgets) c.category: c.limit};
    final ctrls = {
      for (final c in {...cats, ...current.keys})
        c: TextEditingController(text: (current[c] ?? 0) > 0 ? Fmt.money(current[c]!).replaceAll(' ₫', '') : ''),
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ngân sách theo danh mục'),
        content: SizedBox(
          width: 440,
          child: ListView(
            shrinkWrap: true,
            children: [
              Text(
                'Hạn mức mỗi tháng. Để trống nếu không đặt. Dùng đến 80% và 100% cả nhóm nhận cảnh báo.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 8),
              for (final e in ctrls.entries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text(e.key)),
                      SizedBox(
                        width: 150,
                        child: TextField(
                          controller: e.value,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.right,
                          decoration: const InputDecoration(isDense: true, suffixText: '₫'),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')),
          FilledButton(
            onPressed: () async {
              final items = [
                for (final e in ctrls.entries)
                  if (Validators.parseNumber(e.value.text) > 0) (category: e.key, limit: Validators.parseNumber(e.value.text).toDouble()),
              ];
              if (await runAction(c, () => _service.setCategoryBudgets(g.id, items), success: 'Đã lưu ngân sách danh mục') && c.mounted) {
                Navigator.pop(c, true);
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    for (final c in ctrls.values) {
      c.dispose();
    }
    if (ok == true && mounted) setState(_load);
  }

  Future<void> _changeAvatar(GroupDetail g) async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
    if (img == null || !mounted) return;
    if (await runAction(context, () => _service.updateAvatar(g.id, img), success: 'Đã đổi ảnh nhóm') && mounted) setState(_load);
  }

  /// Xuất báo cáo tháng đang xem: Excel (.csv) hoặc PDF (trang in).
  Future<void> _export(String kind) async {
    try {
      final links = await _service.reportLinks(widget.groupId, month: _month.month, year: _month.year);
      final url = '${ApiConfig.baseUrl}${kind == 'excel' ? links.excel : links.pdf}';
      if (kIsWeb) {
        openInNewTab(url);
      } else {
        await Clipboard.setData(ClipboardData(text: url));
        if (mounted) showSnack(context, 'Đã chép đường dẫn báo cáo, dán vào trình duyệt để mở (hiệu lực 5 phút)');
      }
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    }
  }

  void _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(_load);
  }

  /// Công nợ của bạn trong nhóm: khoản chờ bạn xác nhận, bạn cần trả ai / ai cần trả bạn. Bấm để vào trang Công nợ.
  Widget _myDebtCard(GroupDetail g) {
    final me = context.read<AuthProvider>().user?.id;
    final net = g.myNet;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _open(GroupDebtsScreen(groupId: g.id)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.swap_horiz_rounded, color: net < -1 ? AppColors.danger : AppColors.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      net.abs() < 1
                          ? 'Công nợ của bạn: sòng phẳng'
                          : (net > 0 ? 'Nhóm còn nợ bạn ${Fmt.money(net)}' : 'Bạn đang nợ ${Fmt.money(-net)}'),
                      style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
              if (g.pendingForMe > 0) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    '${g.pendingForMe} khoản trả nợ đang chờ bạn xác nhận. Bấm để xem.',
                    style: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
              for (final t in g.myTransfers.take(3))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    t.fromUserId == me
                        ? '• Bạn cần trả ${t.toName} ${Fmt.money(t.amount)}'
                        : '• ${t.fromName} cần trả bạn ${Fmt.money(t.amount)}',
                    style: TextStyle(color: t.fromUserId == me ? AppColors.danger : AppColors.textSecondary),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<MemberRef> _memberRefs(GroupDetail g) => [for (final m in g.members) (id: m.userId, name: m.name)];

  Future<void> _toggleCoAdmin(GroupDetail g, GroupMemberStat m) async {
    final ok = await confirmDialog(
      context,
      title: m.isCoAdmin ? 'Bỏ phó nhóm' : 'Chọn làm phó nhóm',
      message: m.isCoAdmin
          ? 'Bỏ quyền phó nhóm của ${m.name}?'
          : '${m.name} sẽ được sửa nhóm, ngân sách, thêm / xóa thành viên và sửa các khoản thu chi.',
    );
    if (!ok || !mounted) return;
    if (await runAction(context, () => _service.setCoAdmin(g.id, m.userId, !m.isCoAdmin), success: 'Đã cập nhật') && mounted) {
      setState(_load);
    }
  }

  /// Đổi mã mời: mã cũ hết hiệu lực (người đã bị xóa không tự vào lại được).
  Future<void> _renewCode(GroupDetail g) async {
    final ok = await confirmDialog(
      context,
      title: 'Đổi mã mời',
      message: 'Mã ${g.inviteCode} sẽ không dùng được nữa. Ai muốn vào nhóm phải dùng mã mới. Khi xóa thành viên, app cũng tự đổi mã.',
      confirmText: 'Đổi mã',
    );
    if (!ok || !mounted) return;
    if (await runAction(context, () => _service.renewInviteCode(g.id), success: 'Đã đổi mã mời') && mounted) setState(_load);
  }

  /// Chuyển quyền trưởng nhóm cho thành viên khác; mình thành phó nhóm.
  Future<void> _transferOwner(GroupDetail g, GroupMemberStat m) async {
    final ok = await confirmDialog(
      context,
      title: 'Chuyển trưởng nhóm',
      message: '${m.name} sẽ là trưởng nhóm (xóa nhóm, chọn phó nhóm, trả lại quỹ). Bạn sẽ thành phó nhóm và có thể rời nhóm.',
      confirmText: 'Chuyển quyền',
    );
    if (!ok || !mounted) return;
    if (await runAction(context, () => _service.transferOwner(g.id, m.userId), success: 'Đã chuyển quyền trưởng nhóm') && mounted) {
      setState(_load);
    }
  }

  Future<void> _leaveOrDelete(GroupDetail g) async {
    final ok = await confirmDialog(
      context,
      title: g.isOwner ? 'Xóa nhóm' : 'Rời nhóm',
      message: g.isOwner
          ? 'Xóa nhóm "${g.name}"? Các đơn hàng vẫn được giữ nhưng không còn thuộc nhóm. '
                'Nhóm phải hết công nợ và quỹ đã trả lại. Muốn rời nhóm mà không xóa thì chuyển quyền trưởng nhóm trước.'
          : 'Bạn có chắc muốn rời nhóm "${g.name}"? Công nợ cũ của bạn vẫn được giữ, vào lại nhóm sẽ tính tiếp đúng như cũ.',
      confirmText: g.isOwner ? 'Xóa nhóm' : 'Rời nhóm',
      danger: true,
    );
    if (!ok || !mounted) return;
    final done = await runAction(
      context,
      () => g.isOwner ? _service.delete(g.id) : _service.leave(g.id),
      success: g.isOwner ? 'Đã xóa nhóm' : 'Đã rời nhóm',
    );
    if (done && mounted) Navigator.pop(context);
  }

  Future<void> _removeMember(GroupDetail g, GroupMemberStat m) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa thành viên',
      message: 'Xóa ${m.name} khỏi nhóm? Công nợ cũ của ${m.name} vẫn được giữ, không ai phải trả thay.',
      confirmText: 'Xóa',
      danger: true,
    );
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
                    'avatar' => _changeAvatar(g),
                    'catbudget' => _editCategoryBudgets(g),
                    'code' => _renewCode(g),
                    'activity' => _open(GroupActivityScreen(groupId: g.id)),
                    'excel' || 'pdf' => _export(v),
                    _ => _leaveOrDelete(g),
                  },
                  itemBuilder: (_) {
                    PopupMenuItem<String> item(String v, IconData icon, String text) => PopupMenuItem(
                      value: v,
                      child: Row(
                        children: [
                          Icon(icon, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Text(text),
                        ],
                      ),
                    );
                    return [
                      item('friends', Icons.group_add_rounded, 'Thêm bạn vào nhóm'),
                      if (g.canManage) ...[
                        item('edit', Icons.edit_rounded, 'Sửa nhóm, ngân sách, thời gian'),
                        item('catbudget', Icons.donut_small_rounded, 'Ngân sách theo danh mục'),
                        item('avatar', Icons.image_outlined, 'Đổi ảnh nhóm'),
                        item('code', Icons.key_rounded, 'Đổi mã mời'),
                      ],
                      item('activity', Icons.history_rounded, 'Nhật ký nhóm'),
                      item('excel', Icons.table_view_rounded, 'Xuất Excel tháng ${_month.month}'),
                      item('pdf', Icons.picture_as_pdf_rounded, 'Xuất PDF tháng ${_month.month}'),
                      const PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'x',
                        child: Row(
                          children: [
                            Icon(g.isOwner ? Icons.delete_outline : Icons.logout, color: AppColors.danger),
                            const SizedBox(width: 8),
                            Text(g.isOwner ? 'Xóa nhóm' : 'Rời nhóm', style: const TextStyle(color: AppColors.danger)),
                          ],
                        ),
                      ),
                    ];
                  },
                ),
              const HomeButton(),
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
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        _inviteCard(g),
                        const SizedBox(height: 12),
                        _fundCard(g),
                        const SizedBox(height: 12),
                        _quickActions(g),
                        if (g.pendingForMe > 0 || g.myTransfers.isNotEmpty) ...[const SizedBox(height: 12), _myDebtCard(g)],
                        if (_news.isNotEmpty) ...[const SizedBox(height: 12), _newsCard()],
                        const SizedBox(height: 12),
                        _monthPicker(),
                        const SizedBox(height: 12),
                        _summary(g),
                        if (g.monthly.isNotEmpty) ...[const SizedBox(height: 12), _monthlyChart(g)],
                        if (g.byCategory.isNotEmpty) ...[const SizedBox(height: 12), _chart(g)],
                        SectionTitle('Thành viên (${g.members.length})', actionText: '+ Thêm bạn', onAction: () => _addFriends(g)),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Số bên phải là công nợ hiện tại của mỗi người (tính cả các tháng, đã trừ các lần trả nợ đã xác nhận). '
                            'Trả xong thì về 0 ₫.',
                            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                          ),
                        ),
                        Card(
                          child: Column(
                            children: [
                              for (var i = 0; i < g.members.length; i++) ...[
                                if (i > 0) const Divider(indent: 16, endIndent: 16),
                                _memberTile(g, g.members[i]),
                              ],
                            ],
                          ),
                        ),
                        _ordersSection(),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _quickActions(GroupDetail g) {
    Widget action(IconData icon, String label, Color color, VoidCallback onTap) => Expanded(
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: Column(
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Row(
      children: [
        action(
          Icons.receipt_long_rounded,
          'Thu chi',
          AppColors.accent,
          () => _open(GroupExpensesScreen(groupId: g.id, members: _memberRefs(g), canManage: g.canManage)),
        ),
        const SizedBox(width: 8),
        action(
          Icons.swap_horiz_rounded,
          g.pendingForMe > 0 ? 'Công nợ (${g.pendingForMe})' : 'Công nợ',
          AppColors.danger,
          () => _open(GroupDebtsScreen(groupId: g.id)),
        ),
        const SizedBox(width: 8),
        action(Icons.history_rounded, 'Nhật ký', AppColors.purple, () => _open(GroupActivityScreen(groupId: g.id))),
        const SizedBox(width: 8),
        action(Icons.insights_rounded, 'Thống kê', AppColors.primaryDark, () => _open(GroupStatsScreen(groupId: g.id))),
      ],
    );
  }

  Widget _inviteCard(GroupDetail g) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(gradient: AppColors.headerGradient, borderRadius: BorderRadius.circular(18)),
    child: Row(
      children: [
        InkWell(
          onTap: g.canManage ? () => _changeAvatar(g) : null,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: 64,
            height: 64,
            margin: const EdgeInsets.only(right: 14),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(16)),
            clipBehavior: Clip.antiAlias,
            child: g.avatarUrl != null
                ? Image.network(
                    ApiConfig.imageUrl(g.avatarUrl)!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(Icons.groups_rounded, color: Colors.white, size: 34),
                  )
                : Icon(g.canManage ? Icons.add_a_photo_outlined : Icons.groups_rounded, color: Colors.white, size: 30),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (g.startDate != null || g.endDate != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.event_rounded, color: Colors.white70, size: 16),
                      const SizedBox(width: 4),
                      Text(
                        '${g.startDate == null ? '...' : Fmt.date(g.startDate!)} → ${g.endDate == null ? '...' : Fmt.date(g.endDate!)}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              if (g.description?.isNotEmpty == true) Text(g.description!, style: TextStyle(color: Colors.white.withValues(alpha: 0.9))),
              const SizedBox(height: 6),
              const Text('Mã mời thành viên', style: TextStyle(color: Colors.white70, fontSize: 12)),
              Text(
                g.inviteCode,
                style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 3),
              ),
            ],
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Sao chép mã mời',
          onPressed: () {
            Clipboard.setData(ClipboardData(text: g.inviteCode));
            showSnack(context, 'Đã sao chép mã mời ${g.inviteCode}');
          },
          icon: const Icon(Icons.copy_rounded),
        ),
      ],
    ),
  );

  Widget _monthPicker() {
    final now = DateTime.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    return Row(
      children: [
        IconButton.outlined(onPressed: () => _changeMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
        Expanded(
          child: Text(
            'Tháng ${_month.month}/${_month.year}',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
          ),
        ),
        IconButton.outlined(onPressed: isCurrent ? null : () => _changeMonth(1), icon: const Icon(Icons.chevron_right_rounded)),
      ],
    );
  }

  /// Thanh tiến độ ngân sách: xanh dưới 80%, vàng 80-100%, đỏ khi vượt.
  Widget _budgetBar(String label, double spent, double limit, {bool dense = false}) {
    final ratio = limit > 0 ? spent / limit : 0.0;
    final color = ratio > 1 ? AppColors.danger : (ratio >= 0.8 ? AppColors.warning : AppColors.primary);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: dense ? 6 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: TextStyle(fontWeight: dense ? FontWeight.w500 : FontWeight.w600)),
              ),
              Text(
                '${Fmt.compact(spent)} / ${Fmt.compact(limit)}',
                style: TextStyle(fontWeight: FontWeight.w800, color: color),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0),
              minHeight: dense ? 6 : 10,
              backgroundColor: AppColors.primarySoft,
              color: color,
            ),
          ),
          if (!dense) ...[
            const SizedBox(height: 6),
            Text(
              ratio > 1
                  ? 'Đã vượt ${Fmt.money(spent - limit)}'
                  : 'Còn lại ${Fmt.money(limit - spent)} (${(ratio * 100).toStringAsFixed(0)}%)',
              style: TextStyle(color: ratio > 1 ? AppColors.danger : AppColors.textSecondary, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summary(GroupDetail g) {
    final ratio = g.monthlyBudget > 0 ? g.totalSpent / g.monthlyBudget : 0.0;
    Widget stat(String label, String value, IconData icon, Color color) => Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 8),
              Text(
                value,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
              ),
              Text(label, style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
    return Column(
      children: [
        Row(
          children: [
            stat('Tổng chi tiêu', Fmt.money(g.totalSpent), Icons.account_balance_wallet_rounded, AppColors.primary),
            const SizedBox(width: 10),
            stat('Mỗi người', Fmt.money(g.sharePerMember), Icons.person_rounded, AppColors.accent),
          ],
        ),
        if (g.totalIncome > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Khoản thu trong tháng: ${Fmt.money(g.totalIncome)}',
              style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w600),
            ),
          ),
        if (g.weeklyBudget > 0 && _month.year == DateTime.now().year && _month.month == DateTime.now().month) ...[
          const SizedBox(height: 10),
          Card(
            child: Padding(padding: const EdgeInsets.all(14), child: _budgetBar('Ngân sách tuần này', g.weekSpent, g.weeklyBudget)),
          ),
        ],
        if (g.categoryBudgets.isNotEmpty) ...[
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Ngân sách theo danh mục', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      if (g.canManage) TextButton(onPressed: () => _editCategoryBudgets(g), child: const Text('Sửa')),
                    ],
                  ),
                  for (final c in g.categoryBudgets) _budgetBar(c.category, c.spent, c.limit, dense: true),
                ],
              ),
            ),
          ),
        ],
        if (g.monthlyBudget > 0) ...[
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('Ngân sách tháng', style: TextStyle(fontWeight: FontWeight.w600)),
                      const Spacer(),
                      Text(
                        '${(ratio * 100).toStringAsFixed(0)}%',
                        style: TextStyle(fontWeight: FontWeight.w800, color: ratio > 1 ? AppColors.danger : AppColors.primaryDark),
                      ),
                    ],
                  ),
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
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Đơn hàng của nhóm: mới nhất trước, 10 đơn mỗi trang.
  Widget _ordersSection() => FutureBuilder<Paged<Order>>(
    future: _orders,
    builder: (context, snap) {
      final data = snap.data;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle('Đơn hàng của nhóm (${data?.totalItems ?? 0})'),
          if (snap.hasError)
            ErrorView(error: snap.error!, onRetry: () => setState(_loadOrders))
          else if (data == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (data.items.isEmpty)
            Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Chưa có đơn hàng nào trong tháng. Khi đặt hàng, chọn nhóm ở mục "Tính vào chi tiêu nhóm".',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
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
        ],
      );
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chi tiêu 6 tháng gần nhất',
              style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
            ),
            if (g.monthlyBudget > 0)
              Text(
                'Đường kẻ cam là ngân sách ${Fmt.money(g.monthlyBudget)}/tháng',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            const SizedBox(height: 16),
            SizedBox(
              height: 190,
              child: BarChart(
                BarChartData(
                  maxY: axisTop,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: step,
                    getDrawingHorizontalLine: (_) => FlLine(color: AppColors.border, strokeWidth: 1),
                  ),
                  extraLinesData: ExtraLinesData(
                    horizontalLines: [
                      if (g.monthlyBudget > 0)
                        HorizontalLine(y: g.monthlyBudget, color: AppColors.accent, strokeWidth: 2, dashArray: [6, 4]),
                    ],
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => AppColors.navy,
                      getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                        Fmt.money(rod.toY),
                        const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12),
                      ),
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
                        getTitlesWidget: (v, meta) => Text(Fmt.compact(v), style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (v, _) {
                          final m = g.monthly[v.toInt()];
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('T${m.month}/${m.year % 100}', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < g.monthly.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: g.monthly[i].total,
                            width: 24,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                            color: g.monthly[i].month == g.month && g.monthly[i].year == g.year
                                ? AppColors.primaryDark
                                : AppColors.primary.withValues(alpha: 0.45),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chart(GroupDetail g) {
    final total = g.byCategory.fold<double>(0, (s, e) => s + e.value);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chi tiêu theo danh mục',
              style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                SizedBox(
                  width: 150,
                  height: 150,
                  child: PieChart(
                    PieChartData(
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
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    children: [
                      for (var i = 0; i < g.byCategory.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: AppColors.palette[i % AppColors.palette.length],
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(child: Text(g.byCategory[i].key, overflow: TextOverflow.ellipsis)),
                              Text(Fmt.money(g.byCategory[i].value), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Thẻ "Thông báo mới nhất" của nhóm (3 thông báo gần nhất gửi cho mình về nhóm này).
  Widget _newsCard() => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.notifications_active_rounded, color: AppColors.accent, size: 20),
              const SizedBox(width: 8),
              Text(
                'Thông báo mới nhất',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
              ),
            ],
          ),
          for (final n in _news)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    n.type == 'budget' ? Icons.warning_amber_rounded : Icons.circle,
                    size: n.type == 'budget' ? 18 : 8,
                    color: n.type == 'budget' ? AppColors.danger : AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(n.title, style: TextStyle(fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w700)),
                        Text(
                          [if (n.body != null) n.body!, Fmt.dateTime(n.createdAt)].join(' · '),
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  /// Thông tin một thành viên: vai trò, ngày vào nhóm, đã trả hộ / công nợ tháng đang xem, đóng góp quỹ, hoạt động gần đây.
  Future<void> _showMember(GroupDetail g, GroupMemberStat m) async {
    final activities = _service.activities(g.id, userId: m.userId);
    final contributed = _fund?.members.where((x) => x.userId == m.userId).firstOrNull;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (c, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Row(
              children: [
                UserAvatar(name: m.name, initials: m.initials, url: m.avatarUrl, radius: 30),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.name,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.navy),
                      ),
                      Text(m.email, style: TextStyle(color: AppColors.textSecondary)),
                      const SizedBox(height: 4),
                      Pill(
                        text: m.isOwner ? 'Trưởng nhóm' : (m.isCoAdmin ? 'Phó nhóm' : 'Thành viên'),
                        color: m.isOwner ? AppColors.accent : (m.isCoAdmin ? AppColors.purple : AppColors.primaryDark),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    if (m.joinedAt != null) _infoLine('Vào nhóm', Fmt.date(m.joinedAt!)),
                    _infoLine('Đã trả hộ tháng ${g.month}/${g.year}', Fmt.money(m.paid)),
                    _infoLine(
                      m.balance >= 0 ? 'Được nhận lại' : 'Cần đóng thêm',
                      Fmt.money(m.balance.abs()),
                      color: m.balance >= 0 ? AppColors.success : AppColors.danger,
                    ),
                    if (contributed != null)
                      _infoLine(
                        'Đã góp quỹ tháng này',
                        contributed.target > 0
                            ? '${Fmt.money(contributed.contributed)} / ${Fmt.money(contributed.target)}'
                            : Fmt.money(contributed.contributed),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Hoạt động gần đây',
              style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
            ),
            FutureBuilder<Paged<GroupActivityItem>>(
              future: activities,
              builder: (c, snap) {
                if (!snap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final items = snap.data!.items.take(8).toList();
                if (items.isEmpty) return const Padding(padding: EdgeInsets.all(12), child: Text('Chưa có hoạt động nào'));
                return Column(
                  children: [
                    for (final a in items)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.history_rounded, size: 20),
                        title: Text(a.action),
                        subtitle: Text(Fmt.dateTime(a.createdAt)),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoLine(String label, String value, {Color? color}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: TextStyle(color: AppColors.textSecondary)),
        ),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.w700, color: color),
        ),
      ],
    ),
  );

  Widget _memberTile(GroupDetail g, GroupMemberStat m) {
    // Bên phải: công nợ hiện tại (đã trừ các lần trả nợ) nên ai trả xong là về 0, ai được chia khoản thu thì hiện được nhận lại
    final net = m.debtNet;
    final settled = net.abs() < 1;
    final (label, color) = settled
        ? ('Đã sòng phẳng', AppColors.textSecondary)
        : net > 0
        ? ('Được nhận lại', AppColors.success)
        : ('Còn nợ', AppColors.danger);
    final canRemove = g.canManage && !m.isOwner && (g.isOwner || !m.isCoAdmin);
    return ListTile(
      onTap: () => _showMember(g, m),
      leading: UserAvatar(name: m.name, initials: m.initials, url: m.avatarUrl),
      title: Row(
        children: [
          Flexible(
            child: Text(
              m.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (m.isOwner) ...[const SizedBox(width: 6), const Pill(text: 'Trưởng nhóm', color: AppColors.accent, icon: Icons.star_rounded)],
          if (m.isCoAdmin) ...[
            const SizedBox(width: 6),
            const Pill(text: 'Phó nhóm', color: AppColors.purple, icon: Icons.shield_outlined),
          ],
        ],
      ),
      subtitle: Text(
        'Tháng ${g.month}: đã trả hộ ${Fmt.money(m.paid)} · ${m.orderCount} khoản'
        '${m.fundUsed > 0 ? ' · góp quỹ đã dùng ${Fmt.money(m.fundUsed)}' : ''}'
        '${m.incomeHeld > 0 ? ' · đang giữ tiền thu ${Fmt.money(m.incomeHeld)}' : ''}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(label, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              Text(
                Fmt.money(settled ? 0 : net.abs()),
                style: TextStyle(fontWeight: FontWeight.w800, color: color),
              ),
            ],
          ),
          if ((g.isOwner && !m.isOwner) || canRemove)
            PopupMenuButton<String>(
              onSelected: (v) => switch (v) {
                'co' => _toggleCoAdmin(g, m),
                'owner' => _transferOwner(g, m),
                _ => _removeMember(g, m),
              },
              itemBuilder: (_) => [
                if (g.isOwner && !m.isOwner) PopupMenuItem(value: 'co', child: Text(m.isCoAdmin ? 'Bỏ phó nhóm' : 'Chọn làm phó nhóm')),
                if (g.isOwner && !m.isOwner) const PopupMenuItem(value: 'owner', child: Text('Chuyển trưởng nhóm cho người này')),
                if (canRemove)
                  const PopupMenuItem(
                    value: 'rm',
                    child: Text('Xóa khỏi nhóm', style: TextStyle(color: AppColors.danger)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
