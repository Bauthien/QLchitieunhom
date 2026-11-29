import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/models.dart';
import '../../../data/services/admin_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common.dart';
import '../../../widgets/pagination_bar.dart';

/// [ADMIN] Quản lý member + quản lý role người dùng:
/// danh sách (phân trang, tìm kiếm, lọc role), thêm tài khoản, đổi role, khóa/mở khóa, xóa.
class UserListScreen extends StatefulWidget {
  const UserListScreen({super.key});

  @override
  State<UserListScreen> createState() => _UserListScreenState();
}

class _UserListScreenState extends State<UserListScreen> {
  final _service = AdminService();
  final _search = TextEditingController();
  Timer? _debounce;
  late Future<Paged<AppUser>> _future;
  String? _role;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _load() => _future = _service.users(search: _search.text.trim(), role: _role, page: _page, pageSize: 10);
  void _reload({bool resetPage = false}) => setState(() {
    if (resetPage) _page = 1;
    _load();
  });

  Future<void> _changeRole(AppUser u) async {
    String selected = u.role;
    final role = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: Text('Phân quyền cho ${u.fullName}'),
          content: RadioGroup<String>(
            groupValue: selected,
            onChanged: (v) => setD(() => selected = v!),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RadioListTile(
                  value: 'Member',
                  title: Text('Member'),
                  subtitle: Text('Mua sắm, đặt hàng, quản lý nhóm chi tiêu'),
                  secondary: Icon(Icons.person_rounded),
                ),
                RadioListTile(
                  value: 'Admin',
                  title: Text('Admin'),
                  subtitle: Text('Quản lý danh mục, sản phẩm, đơn hàng, người dùng'),
                  secondary: Icon(Icons.admin_panel_settings_rounded),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.pop(c, selected), child: const Text('Lưu')),
          ],
        ),
      ),
    );
    if (role == null || role == u.role || !mounted) return;
    if (await runAction(context, () => _service.updateRole(u.id, role), success: 'Đã đổi role của ${u.fullName} thành $role')) _reload();
  }

  Future<void> _toggleLock(AppUser u) async {
    final lock = !u.isLocked;
    final ok = await confirmDialog(
      context,
      title: lock ? 'Khóa tài khoản' : 'Mở khóa tài khoản',
      message: lock ? '${u.fullName} sẽ không thể đăng nhập cho đến khi được mở khóa.' : 'Cho phép ${u.fullName} đăng nhập lại?',
      confirmText: lock ? 'Khóa' : 'Mở khóa',
      danger: lock,
    );
    if (!ok || !mounted) return;
    if (await runAction(context, () => _service.setLocked(u.id, lock), success: lock ? 'Đã khóa tài khoản' : 'Đã mở khóa')) _reload();
  }

  Future<void> _delete(AppUser u) async {
    final ok = await confirmDialog(
      context,
      title: 'Xóa người dùng',
      message: 'Xóa vĩnh viễn tài khoản ${u.email}?',
      confirmText: 'Xóa',
      danger: true,
    );
    if (!ok || !mounted) return;
    if (await runAction(context, () => _service.deleteUser(u.id), success: 'Đã xóa người dùng')) _reload();
  }

  Future<void> _create() async {
    final form = GlobalKey<FormState>();
    final name = TextEditingController();
    final email = TextEditingController();
    final phone = TextEditingController();
    final pass = TextEditingController();
    String role = 'Member';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('Thêm người dùng'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: name,
                      decoration: const InputDecoration(labelText: 'Họ tên'),
                      validator: (v) => Validators.required(v, 'họ tên'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: email,
                      decoration: const InputDecoration(labelText: 'Email'),
                      validator: Validators.email,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: phone,
                      decoration: const InputDecoration(labelText: 'Số điện thoại'),
                      validator: (v) => Validators.phone(v, required: false),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: pass,
                      decoration: const InputDecoration(labelText: 'Mật khẩu'),
                      validator: Validators.password,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: role,
                      decoration: const InputDecoration(labelText: 'Role'),
                      items: const [
                        DropdownMenuItem(value: 'Member', child: Text('Member')),
                        DropdownMenuItem(value: 'Admin', child: Text('Admin')),
                      ],
                      onChanged: (v) => setD(() => role = v!),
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
                  () => _service.createUser(
                    fullName: name.text.trim(),
                    email: email.text.trim(),
                    password: pass.text,
                    phone: phone.text.trim().isEmpty ? null : phone.text.trim(),
                    role: role,
                  ),
                  success: 'Đã thêm người dùng',
                );
                if (done && c.mounted) Navigator.pop(c, true);
              },
              child: const Text('Thêm'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) _reload(resetPage: true);
  }

  @override
  Widget build(BuildContext context) {
    final meId = context.watch<AuthProvider>().user?.id;
    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: const Text('Quản lý người dùng'), automaticallyImplyLeading: false),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Thêm người dùng'),
      ),
      body: ResponsiveCenter(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _search,
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 400), () => _reload(resetPage: true));
                },
                decoration: const InputDecoration(hintText: 'Tìm theo tên, email, số điện thoại', prefixIcon: Icon(Icons.search_rounded)),
              ),
            ),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                children: [
                  for (final r in [null, 'Admin', 'Member'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Center(
                        child: FilterPill(
                          label: r ?? 'Tất cả',
                          selected: _role == r,
                          onTap: () {
                            _role = r;
                            _reload(resetPage: true);
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<Paged<AppUser>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
                  if (!snap.hasData) return const LoadingView();
                  final data = snap.data!;
                  if (data.items.isEmpty) return const EmptyView(icon: Icons.person_search_rounded, title: 'Không tìm thấy người dùng');
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                    children: [
                      for (final u in data.items) ...[
                        _UserTile(
                          user: u,
                          isMe: u.id == meId,
                          onRole: () => _changeRole(u),
                          onLock: () => _toggleLock(u),
                          onDelete: () => _delete(u),
                        ),
                        const SizedBox(height: 10),
                      ],
                      PaginationBar(
                        page: data.page,
                        totalPages: data.totalPages,
                        totalItems: data.totalItems,
                        onPageChanged: (p) => setState(() {
                          _page = p;
                          _load();
                        }),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  final AppUser user;
  final bool isMe;
  final VoidCallback onRole;
  final VoidCallback onLock;
  final VoidCallback onDelete;
  const _UserTile({required this.user, required this.isMe, required this.onRole, required this.onLock, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final u = user;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            UserAvatar(name: u.fullName, initials: u.initials, url: u.avatarUrl),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          u.fullName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (isMe) Text('  (bạn)', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    ],
                  ),
                  Text(
                    u.email,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Pill(
                        text: u.role,
                        color: u.isAdmin ? AppColors.accent : AppColors.primaryDark,
                        icon: u.isAdmin ? Icons.admin_panel_settings_rounded : Icons.person_rounded,
                      ),
                      if (u.isLocked) const Pill(text: 'Đã khóa', color: AppColors.danger, icon: Icons.lock_rounded),
                      if (!u.isEmailVerified) const Pill(text: 'Chưa xác thực', color: AppColors.warning),
                      if (u.provider == 'google') const Pill(text: 'Google', color: AppColors.purple),
                      if (u.provider == 'facebook') const Pill(text: 'Facebook', color: Color(0xFF1877F2)),
                      Pill(text: 'Từ ${Fmt.date(u.createdAt)}', color: AppColors.textSecondary),
                    ],
                  ),
                ],
              ),
            ),
            if (!isMe)
              PopupMenuButton<String>(
                tooltip: 'Thao tác',
                onSelected: (v) {
                  if (v == 'role') onRole();
                  if (v == 'lock') onLock();
                  if (v == 'delete') onDelete();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'role',
                    child: ListTile(leading: Icon(Icons.shield_outlined), title: Text('Đổi role')),
                  ),
                  PopupMenuItem(
                    value: 'lock',
                    child: ListTile(
                      leading: Icon(u.isLocked ? Icons.lock_open_rounded : Icons.lock_outline_rounded),
                      title: Text(u.isLocked ? 'Mở khóa' : 'Khóa tài khoản'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      leading: Icon(Icons.delete_outline, color: AppColors.danger),
                      title: Text('Xóa', style: TextStyle(color: AppColors.danger)),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
