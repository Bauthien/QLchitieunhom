import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/realtime_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/services/friend_service.dart';
import '../../../widgets/common.dart';

/// [MEMBER] Bạn bè: danh sách bạn, lời mời kết bạn (đã nhận / đã gửi), tìm người để kết bạn.
/// Bạn bè thêm được thẳng vào nhóm chi tiêu (trang nhóm > "Thêm bạn vào nhóm").
class FriendsScreen extends StatefulWidget {
  /// Mở sẵn tab: 0 = Bạn bè, 1 = Lời mời, 2 = Tìm bạn.
  final int initialTab;
  const FriendsScreen({super.key, this.initialTab = 0});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _service = FriendService();
  final _search = TextEditingController();
  late Future<FriendLists> _future;
  Future<List<UserSearchResult>>? _results;
  Timer? _debounce;
  StreamSubscription<RealtimeEvent>? _realtime;

  @override
  void initState() {
    super.initState();
    _future = _service.lists();
    // Người khác gửi lời mời / đồng ý kết bạn thì danh sách cập nhật ngay
    _realtime = RealtimeService.instance.events.where((e) => e.isFriend).listen((_) {
      if (mounted) _reload();
    });
  }

  @override
  void dispose() {
    _realtime?.cancel();
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _reload() => setState(() {
    _future = _service.lists();
    if (_search.text.trim().length >= 2) _results = _service.search(_search.text.trim());
  });

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      setState(() => _results = q.trim().length < 2 ? null : _service.search(q.trim()));
    });
  }

  Future<void> _act(Future<void> Function() action, String? success) async {
    if (await runAction(context, action, success: success) && mounted) _reload();
  }

  Future<void> _unfriend(PublicUser u) async {
    final ok = await confirmDialog(
      context,
      title: 'Hủy kết bạn',
      message: 'Hủy kết bạn với ${u.fullName}?',
      confirmText: 'Hủy kết bạn',
      danger: true,
    );
    if (ok && mounted) await _act(() => _service.unfriend(u.id), 'Đã hủy kết bạn');
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<FriendLists>(
      future: _future,
      builder: (context, snap) {
        final data = snap.data;
        return DefaultTabController(
          length: 3,
          initialIndex: widget.initialTab,
          child: Scaffold(
            appBar: AppBar(
              actions: const [HomeButton()],
              title: const Text('Bạn bè'),
              bottom: TabBar(
                tabs: [
                  Tab(text: 'Bạn bè${data == null ? '' : ' (${data.friends.length})'}'),
                  Tab(
                    child: Badge(
                      isLabelVisible: (data?.incoming.length ?? 0) > 0,
                      label: Text('${data?.incoming.length ?? 0}'),
                      offset: const Offset(14, -4),
                      child: const Text('Lời mời'),
                    ),
                  ),
                  const Tab(text: 'Tìm bạn'),
                ],
              ),
            ),
            body: snap.hasError
                ? ErrorView(error: snap.error!, onRetry: _reload)
                : data == null
                ? const LoadingView()
                : TabBarView(children: [_friendsTab(data), _requestsTab(data), _searchTab()]),
          ),
        );
      },
    );
  }

  Widget _list(List<Widget> children) => ResponsiveCenter(
    maxWidth: 760,
    child: RefreshIndicator(
      onRefresh: () async => _reload(),
      child: ListView(padding: const EdgeInsets.all(16), children: children),
    ),
  );

  Widget _friendsTab(FriendLists d) {
    if (d.friends.isEmpty) {
      return EmptyView(
        icon: Icons.people_outline_rounded,
        title: 'Chưa có bạn bè',
        message: 'Vào tab "Tìm bạn" để kết bạn, rồi thêm bạn thẳng vào nhóm chi tiêu.',
      );
    }
    return _list([
      Card(
        child: Column(
          children: [
            for (var i = 0; i < d.friends.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 72),
              _UserTile(
                user: d.friends[i].user,
                subtitle: d.friends[i].since == null ? d.friends[i].user.email : 'Bạn bè từ ${Fmt.date(d.friends[i].since!)}',
                trailing: PopupMenuButton<String>(
                  onSelected: (_) => _unfriend(d.friends[i].user),
                  itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Hủy kết bạn'))],
                ),
              ),
            ],
          ],
        ),
      ),
    ]);
  }

  Widget _requestsTab(FriendLists d) {
    if (d.incoming.isEmpty && d.outgoing.isEmpty) {
      return const EmptyView(icon: Icons.mark_email_unread_outlined, title: 'Không có lời mời nào');
    }
    return _list([
      if (d.incoming.isNotEmpty) ...[
        SectionTitle('Lời mời kết bạn (${d.incoming.length})'),
        Card(
          child: Column(
            children: [
              for (final f in d.incoming)
                _UserTile(
                  user: f.user,
                  subtitle: 'Gửi lúc ${Fmt.dateTime(f.createdAt)}',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton(
                        onPressed: () => _act(() => _service.accept(f.friendshipId), 'Bạn và ${f.user.fullName} đã là bạn bè'),
                        child: const Text('Đồng ý'),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        onPressed: () => _act(() => _service.deleteRequest(f.friendshipId), 'Đã từ chối lời mời'),
                        child: const Text('Từ chối'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
      if (d.outgoing.isNotEmpty) ...[
        SectionTitle('Đã gửi, chờ đồng ý (${d.outgoing.length})'),
        Card(
          child: Column(
            children: [
              for (final f in d.outgoing)
                _UserTile(
                  user: f.user,
                  subtitle: 'Gửi lúc ${Fmt.dateTime(f.createdAt)}',
                  trailing: TextButton(
                    onPressed: () => _act(() => _service.deleteRequest(f.friendshipId), 'Đã thu hồi lời mời'),
                    child: const Text('Thu hồi'),
                  ),
                ),
            ],
          ),
        ),
      ],
    ]);
  }

  Widget _searchTab() {
    return ResponsiveCenter(
      maxWidth: 760,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: _onSearch,
              decoration: const InputDecoration(
                hintText: 'Nhập tên, email hoặc số điện thoại',
                prefixIcon: Icon(Icons.person_search_rounded),
              ),
            ),
          ),
          Expanded(
            child: _results == null
                ? const EmptyView(icon: Icons.search_rounded, title: 'Tìm bạn để kết bạn', message: 'Nhập ít nhất 2 ký tự')
                : FutureBuilder<List<UserSearchResult>>(
                    future: _results,
                    builder: (context, snap) {
                      if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => _onSearch(_search.text));
                      if (!snap.hasData) return const LoadingView();
                      if (snap.data!.isEmpty) return const EmptyView(icon: Icons.person_off_outlined, title: 'Không tìm thấy ai');
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        children: [
                          Card(
                            child: Column(
                              children: [
                                for (final r in snap.data!) _UserTile(user: r.user, subtitle: r.user.email, trailing: _relationButton(r)),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _relationButton(UserSearchResult r) => switch (r.relation) {
    'friend' => const Pill(text: 'Bạn bè', color: AppColors.success, icon: Icons.check_rounded),
    'outgoing' => Pill(text: 'Đã gửi lời mời', color: AppColors.textSecondary),
    'incoming' => FilledButton(
      onPressed: () => _act(() => _service.accept(r.friendshipId!), 'Bạn và ${r.user.fullName} đã là bạn bè'),
      child: const Text('Đồng ý'),
    ),
    _ => FilledButton.icon(
      onPressed: () async {
        try {
          final msg = await _service.sendRequest(r.user.id);
          if (mounted) showSnack(context, msg);
          _reload();
        } catch (e) {
          if (mounted) showSnack(context, e.toString(), error: true);
        }
      },
      icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
      label: const Text('Kết bạn'),
    ),
  };
}

class _UserTile extends StatelessWidget {
  final PublicUser user;
  final String subtitle;
  final Widget? trailing;
  const _UserTile({required this.user, required this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) => ListTile(
    leading: UserAvatar(name: user.fullName, initials: user.initials, url: user.avatarUrl),
    title: Text(user.fullName, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
    trailing: trailing,
  );
}

/// Hộp thoại chọn bạn bè để thêm vào nhóm (bỏ qua người đã ở trong nhóm).
/// Trả về danh sách id được chọn, null nếu đóng.
Future<List<int>?> pickFriendsForGroup(BuildContext context, {required Set<int> memberIds}) => showDialog<List<int>>(
  context: context,
  builder: (_) => _PickFriendsDialog(memberIds: memberIds),
);

class _PickFriendsDialog extends StatefulWidget {
  final Set<int> memberIds;
  const _PickFriendsDialog({required this.memberIds});

  @override
  State<_PickFriendsDialog> createState() => _PickFriendsDialogState();
}

class _PickFriendsDialogState extends State<_PickFriendsDialog> {
  late final Future<FriendLists> _future = FriendService().lists();
  final _selected = <int>{};

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Thêm bạn vào nhóm'),
      content: SizedBox(
        width: 440,
        child: FutureBuilder<FriendLists>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasError) return Text(snap.error.toString(), style: const TextStyle(color: AppColors.danger));
            if (!snap.hasData) return const SizedBox(height: 120, child: LoadingView());
            final friends = snap.data!.friends;
            if (friends.isEmpty) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Bạn chưa có bạn bè nào. Hãy kết bạn trước, hoặc gửi mã mời của nhóm.'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const FriendsScreen(initialTab: 2)));
                    },
                    icon: const Icon(Icons.person_search_rounded),
                    label: const Text('Tìm bạn'),
                  ),
                ],
              );
            }
            return ListView(
              shrinkWrap: true,
              children: [
                for (final f in friends)
                  Builder(
                    builder: (context) {
                      final inGroup = widget.memberIds.contains(f.user.id);
                      return CheckboxListTile(
                        value: inGroup || _selected.contains(f.user.id),
                        onChanged: inGroup
                            ? null
                            : (v) => setState(() => v == true ? _selected.add(f.user.id) : _selected.remove(f.user.id)),
                        secondary: UserAvatar(name: f.user.fullName, initials: f.user.initials, url: f.user.avatarUrl, radius: 18),
                        title: Text(f.user.fullName),
                        subtitle: Text(inGroup ? 'Đã ở trong nhóm' : f.user.email, maxLines: 1, overflow: TextOverflow.ellipsis),
                      );
                    },
                  ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng')),
        FilledButton(
          onPressed: _selected.isEmpty ? null : () => Navigator.pop(context, _selected.toList()),
          child: Text(_selected.isEmpty ? 'Thêm' : 'Thêm ${_selected.length} người'),
        ),
      ],
    );
  }
}
