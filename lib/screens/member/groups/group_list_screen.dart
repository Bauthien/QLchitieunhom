import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/models.dart';
import '../../../data/services/group_service.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/common.dart';
import 'group_debts_screen.dart';
import 'group_detail_screen.dart';

/// [MEMBER] Danh sách nhóm chi tiêu: tạo nhóm, tham gia bằng mã mời.
class GroupListScreen extends StatefulWidget {
  const GroupListScreen({super.key});

  @override
  State<GroupListScreen> createState() => GroupListScreenState();
}

class GroupListScreenState extends State<GroupListScreen> {
  final _service = GroupService();
  late Future<List<GroupSummary>> _future;
  // Nhóm đã rời nhưng còn công nợ: vẫn vào trả / nhận nốt được
  late Future<List<({int id, String name, double net, int pending})>> _former;

  @override
  void initState() {
    super.initState();
    _future = _service.myGroups();
    _former = _service.formerGroups();
  }

  void reload() => setState(() {
    _future = _service.myGroups();
    _former = _service.formerGroups();
  });

  /// Thẻ "Công nợ ở nhóm đã rời": bấm để mở trang Công nợ của nhóm đó.
  Widget _formerCard() => FutureBuilder(
    future: _former,
    builder: (context, snap) {
      final list = snap.data ?? [];
      if (list.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Text(
                  'Công nợ ở nhóm bạn đã rời',
                  style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
                ),
              ),
              for (final f in list)
                ListTile(
                  leading: Icon(Icons.swap_horiz_rounded, color: f.net < 0 ? AppColors.danger : AppColors.success),
                  title: Text(f.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    [
                      if (f.net.abs() >= 1) f.net > 0 ? 'Bạn được nhận lại ${Fmt.money(f.net)}' : 'Bạn còn nợ ${Fmt.money(-f.net)}',
                      if (f.pending > 0) '${f.pending} khoản đang chờ xác nhận',
                    ].join(' · '),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => GroupDebtsScreen(groupId: f.id)));
                    reload();
                  },
                ),
            ],
          ),
        ),
      );
    },
  );

  Future<void> _open(GroupSummary g) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => GroupDetailScreen(groupId: g.id)));
    reload();
  }

  Future<void> _create() async {
    final form = GlobalKey<FormState>();
    final name = TextEditingController();
    final desc = TextEditingController();
    final budget = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tạo nhóm mới'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: name,
                  autofocus: true,
                  validator: (v) => Validators.required(v, 'tên nhóm'),
                  decoration: const InputDecoration(labelText: 'Tên nhóm', hintText: 'VD: Phòng 302 KTX'),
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
              ],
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
                () => _service.create(
                  name: name.text.trim(),
                  description: desc.text.trim(),
                  monthlyBudget: Validators.parseNumber(budget.text),
                ),
                success: 'Đã tạo nhóm',
              );
              if (done && c.mounted) Navigator.pop(c, true);
            },
            child: const Text('Tạo nhóm'),
          ),
        ],
      ),
    );
    if (ok == true) reload();
  }

  Future<void> _join() async {
    final code = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tham gia nhóm'),
        content: TextField(
          controller: code,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Mã mời', hintText: 'VD: PHONG302', prefixIcon: Icon(Icons.vpn_key_outlined)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')),
          FilledButton(
            onPressed: () async {
              if (code.text.trim().isEmpty) return;
              String name = '';
              final done = await runAction(c, () async => name = await _service.join(code.text.trim()));
              if (done && c.mounted) {
                showSnack(c, 'Đã tham gia nhóm "$name"');
                Navigator.pop(c, true);
              }
            },
            child: const Text('Tham gia'),
          ),
        ],
      ),
    );
    if (ok == true) reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nhóm chi tiêu'),
        automaticallyImplyLeading: false,
        actions: [
          TextButton.icon(onPressed: _join, icon: const Icon(Icons.group_add_outlined), label: const Text('Tham gia')),
          const SizedBox(width: 8),
          const HomeButton(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tạo nhóm'),
      ),
      body: FutureBuilder<List<GroupSummary>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: reload);
          if (!snap.hasData) return const LoadingView();
          final groups = snap.data!;
          if (groups.isEmpty) {
            final empty = EmptyView(
              icon: Icons.groups_outlined,
              title: 'Bạn chưa có nhóm nào',
              message: 'Tạo nhóm để mua chung và theo dõi chi tiêu cùng bạn bè, hoặc tham gia bằng mã mời.',
              action: Wrap(
                spacing: 10,
                children: [
                  FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add), label: const Text('Tạo nhóm')),
                  OutlinedButton.icon(onPressed: _join, icon: const Icon(Icons.vpn_key_outlined), label: const Text('Nhập mã mời')),
                ],
              ),
            );
            return ListView(padding: const EdgeInsets.all(16), children: [_formerCard(), empty]);
          }
          return RefreshIndicator(
            onRefresh: () async => reload(),
            child: ResponsiveCenter(
              maxWidth: 900,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                children: [
                  _formerCard(),
                  for (final g in groups) ...[_GroupCard(group: g, onTap: () => _open(g)), const SizedBox(height: 12)],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  final GroupSummary group;
  final VoidCallback onTap;
  const _GroupCard({required this.group, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final g = group;
    final ratio = g.monthlyBudget > 0 ? (g.spentThisMonth / g.monthlyBudget) : 0.0;
    final color = AppColors.palette[g.name.hashCode.abs() % AppColors.palette.length];
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(14)),
                    clipBehavior: Clip.antiAlias,
                    child: g.avatarUrl != null
                        ? AppImage(url: g.avatarUrl, icon: Icons.groups_rounded, width: 48, height: 48)
                        : Icon(Icons.groups_rounded, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          g.name,
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
                        ),
                        Text(
                          '${g.memberCount} thành viên · Trưởng nhóm: ${g.ownerName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (g.isOwner) const Pill(text: 'Trưởng nhóm', color: AppColors.accent, icon: Icons.star_rounded),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text('Đã chi tháng này', style: TextStyle(color: AppColors.textSecondary)),
                  const Spacer(),
                  Text(
                    Fmt.money(g.spentThisMonth),
                    style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
                  ),
                  if (g.monthlyBudget > 0) Text(' / ${Fmt.money(g.monthlyBudget)}', style: TextStyle(color: AppColors.textSecondary)),
                ],
              ),
              if (g.monthlyBudget > 0) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: ratio.clamp(0.0, 1.0),
                    minHeight: 8,
                    backgroundColor: AppColors.primarySoft,
                    color: ratio > 1 ? AppColors.danger : (ratio > 0.8 ? AppColors.warning : AppColors.primary),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
