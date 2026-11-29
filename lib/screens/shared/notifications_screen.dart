import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/network/realtime_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../data/services/notification_service.dart';
import '../../widgets/common.dart';
import '../member/friends/friends_screen.dart';
import '../member/groups/group_detail_screen.dart';
import 'order_detail_screen.dart';

/// Chuông thông báo có số chưa đọc, cập nhật realtime. Bấm để mở danh sách thông báo.
class NotificationBell extends StatefulWidget {
  final bool isAdmin;
  final Color? color;
  const NotificationBell({super.key, this.isAdmin = false, this.color});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  int _count = 0;
  StreamSubscription<RealtimeEvent>? _sub;

  @override
  void initState() {
    super.initState();
    _refresh();
    _sub = RealtimeService.instance.events.where((e) => e.isNotification).listen((_) => _refresh());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final n = await NotificationApi().unreadCount();
      if (mounted) setState(() => _count = n);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Thông báo',
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => NotificationsScreen(isAdmin: widget.isAdmin)));
          _refresh();
        },
        icon: Badge(
          isLabelVisible: _count > 0,
          label: Text(_count > 99 ? '99+' : '$_count'),
          child: Icon(_count > 0 ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, color: widget.color),
        ),
      );
}

/// [DÙNG CHUNG] Danh sách thông báo: đơn hàng, nhóm, bạn bè, ngân sách, quỹ, công nợ.
class NotificationsScreen extends StatefulWidget {
  final bool isAdmin;
  const NotificationsScreen({super.key, this.isAdmin = false});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _api = NotificationApi();
  final _items = <AppNotification>[];
  int _page = 0;
  int _totalPages = 1;
  bool _loading = false;
  Object? _error;
  StreamSubscription<RealtimeEvent>? _sub;

  @override
  void initState() {
    super.initState();
    _reload();
    _sub = RealtimeService.instance.events.where((e) => e.isNotification).listen((_) => _reload());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    _items.clear();
    _page = 0;
    _totalPages = 1;
    await _more();
  }

  Future<void> _more() async {
    if (_loading || _page >= _totalPages) return;
    setState(() => _loading = true);
    try {
      final p = await _api.list(page: _page + 1);
      if (!mounted) return;
      setState(() {
        _items.addAll(p.items);
        _page = p.page;
        _totalPages = p.totalPages;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(AppNotification n) async {
    if (!n.isRead) {
      _api.markRead(n.id).catchError((_) {});
      setState(() => _items[_items.indexOf(n)] = AppNotification(
          id: n.id, type: n.type, title: n.title, body: n.body, link: n.link, isRead: true, createdAt: n.createdAt));
    }
    final link = n.link ?? '';
    final id = int.tryParse(link.split(':').last);
    Widget? page;
    if (link.startsWith('order:') && id != null) page = OrderDetailScreen(orderId: id, isAdmin: widget.isAdmin);
    if (link.startsWith('group:') && id != null) page = GroupDetailScreen(groupId: id);
    if (link.startsWith('friends')) page = FriendsScreen(initialTab: link == 'friends:requests' ? 1 : 0);
    if (page != null) await Navigator.push(context, MaterialPageRoute(builder: (_) => page!));
  }

  static (IconData, Color) _style(String type) => switch (type) {
        'order' => (Icons.receipt_long_rounded, AppColors.primary),
        'budget' => (Icons.warning_amber_rounded, AppColors.danger),
        'fund' => (Icons.savings_rounded, AppColors.success),
        'friend' => (Icons.people_alt_rounded, AppColors.purple),
        'expense' => (Icons.call_split_rounded, AppColors.accent),
        'settlement' => (Icons.payments_rounded, AppColors.accent),
        _ => (Icons.groups_rounded, AppColors.primaryDark),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông báo'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              if (await runAction(context, _api.markAllRead, success: 'Đã đánh dấu tất cả là đã đọc')) _reload();
            },
            icon: const Icon(Icons.done_all_rounded),
            label: const Text('Đọc tất cả'),
          ),
        ],
      ),
      body: _error != null && _items.isEmpty
          ? ErrorView(error: _error!, onRetry: _reload)
          : _items.isEmpty && _loading
              ? const LoadingView()
              : _items.isEmpty
                  ? const EmptyView(icon: Icons.notifications_none_rounded, title: 'Chưa có thông báo nào')
                  : RefreshIndicator(
                      onRefresh: _reload,
                      child: ResponsiveCenter(
                        maxWidth: 760,
                        child: ListView(padding: const EdgeInsets.all(16), children: [
                          Card(
                            child: Column(children: [
                              for (var i = 0; i < _items.length; i++) ...[
                                if (i > 0) const Divider(height: 1, indent: 72),
                                Builder(builder: (context) {
                                  final n = _items[i];
                                  final (icon, color) = _style(n.type);
                                  return ListTile(
                                    tileColor: n.isRead ? null : AppColors.primarySoft.withValues(alpha: 0.5),
                                    onTap: () => _open(n),
                                    leading: CircleAvatar(backgroundColor: color.withValues(alpha: 0.12), child: Icon(icon, color: color)),
                                    title: Text(n.title, style: TextStyle(fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w800)),
                                    subtitle: Text([if (n.body != null) n.body!, Fmt.dateTime(n.createdAt)].join('\n')),
                                    isThreeLine: n.body != null,
                                    trailing: n.isRead ? null : const Icon(Icons.circle, size: 10, color: AppColors.primary),
                                  );
                                }),
                              ],
                            ]),
                          ),
                          if (_page < _totalPages)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Center(child: OutlinedButton(onPressed: _loading ? null : _more, child: const Text('Xem thêm'))),
                            ),
                        ]),
                      ),
                    ),
    );
  }
}
