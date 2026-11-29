import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/network/realtime_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../providers/theme_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../widgets/common.dart';
import '../shared/order_detail_screen.dart';
import '../shared/profile_screen.dart';
import 'cart/cart_screen.dart';
import 'friends/friends_screen.dart';
import 'groups/group_detail_screen.dart';
import 'groups/group_list_screen.dart';
import 'home/home_screen.dart';
import 'orders/my_orders_screen.dart';

/// Khung điều hướng cho ROLE MEMBER.
/// Mobile: thanh điều hướng dưới. Web: thanh điều hướng bên trái.
class MemberShell extends StatefulWidget {
  const MemberShell({super.key});

  /// Cho phép màn hình con chuyển tab (VD: "Xem giỏ hàng").
  static void goToTab(BuildContext context, int index) => context.findAncestorStateOfType<_MemberShellState>()?._select(index);

  static const tabHome = 0, tabGroups = 1, tabCart = 2, tabOrders = 3, tabProfile = 4;

  @override
  State<MemberShell> createState() => _MemberShellState();
}

class _MemberShellState extends State<MemberShell> {
  int _index = 0;
  final _ordersKey = GlobalKey<MyOrdersScreenState>();
  final _groupsKey = GlobalKey<GroupListScreenState>();
  StreamSubscription<RealtimeEvent>? _realtime;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<CartProvider>().load().catchError((_) {}));
    // Realtime: shop xử lý đơn của mình (xác nhận, giao, duyệt trả hàng, hoàn tiền) thì báo ngay
    _realtime = RealtimeService.instance.events.listen((e) {
      if (!mounted) return;
      // Cảnh báo ngân sách, khoản chi mới, trả nợ, nạp quỹ: hiện ngay (đơn hàng / bạn bè có thông báo riêng bên dưới)
      if (e.isNotification && const ['budget', 'expense', 'settlement', 'fund'].contains(e.action)) {
        if (context.read<ThemeProvider>().showPopups) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(e.name ?? ''), backgroundColor: e.action == 'budget' ? AppColors.danger : AppColors.navy));
        }
        return;
      }
      final me = context.read<AuthProvider>().user?.id;
      // Bạn bè gửi lời mời / đồng ý kết bạn, hoặc thêm mình vào nhóm
      if ((e.isFriend && e.toUserId == me && (e.action == 'request' || e.action == 'accepted')) || (e.isGroup && e.action == 'added')) {
        if (e.isGroup) _groupsKey.currentState?.reload();
        final text = e.isGroup
            ? '${e.byName} đã thêm bạn vào nhóm "${e.name}"'
            : e.action == 'request'
            ? '${e.name} gửi lời mời kết bạn'
            : '${e.name} đã đồng ý kết bạn';
        if (context.read<ThemeProvider>().showPopups) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(text),
              backgroundColor: AppColors.navy,
              action: SnackBarAction(
                label: 'Xem',
                textColor: Colors.white,
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        e.isGroup ? GroupDetailScreen(groupId: e.groupId!) : FriendsScreen(initialTab: e.action == 'request' ? 1 : 0),
                  ),
                ),
              ),
            ),
          );
        }
        return;
      }
      if (!e.isOrder || e.userId != me) return;
      final text = switch (e.action) {
        'status' => 'Đơn ${e.orderCode}: ${OrderStatusInfo.of(e.status ?? '').label}',
        'return-approved' => 'Shop đã chấp nhận trả hàng đơn ${e.orderCode}',
        'return-rejected' => 'Shop từ chối trả hàng đơn ${e.orderCode}',
        'refunded' => 'Shop đã hoàn tiền đơn ${e.orderCode}',
        _ => null,
      };
      if (text == null) return;
      _groupsKey.currentState?.reload();
      if (context.read<ThemeProvider>().showPopups) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(text),
            backgroundColor: AppColors.navy,
            action: SnackBarAction(
              label: 'Xem',
              textColor: Colors.white,
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: e.orderId!))),
            ),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _realtime?.cancel();
    super.dispose();
  }

  void _select(int i) {
    setState(() => _index = i);
    // Làm mới dữ liệu khi chuyển tab
    if (i == MemberShell.tabOrders) _ordersKey.currentState?.reload();
    if (i == MemberShell.tabGroups) _groupsKey.currentState?.reload();
    if (i == MemberShell.tabCart) context.read<CartProvider>().load().catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final count = context.watch<CartProvider>().count;
    final pages = [
      const HomeScreen(),
      GroupListScreen(key: _groupsKey),
      const CartScreen(),
      MyOrdersScreen(key: _ordersKey),
      ProfileScreen(
        extraTiles: [
          ProfileMenuTile(icon: Icons.receipt_long_rounded, title: 'Đơn hàng của tôi', onTap: () => _select(MemberShell.tabOrders)),
          ProfileMenuTile(icon: Icons.groups_rounded, title: 'Nhóm chi tiêu của tôi', onTap: () => _select(MemberShell.tabGroups)),
          ProfileMenuTile(
            icon: Icons.people_alt_rounded,
            title: 'Bạn bè',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FriendsScreen())),
          ),
        ],
      ),
    ];

    Widget cartIcon(bool selected) => Badge(
      isLabelVisible: count > 0,
      backgroundColor: AppColors.accent,
      label: Text('$count'),
      child: Icon(selected ? Icons.shopping_cart_rounded : Icons.shopping_cart_outlined),
    );

    final destinations = [
      (Icons.home_outlined, Icons.home_rounded, 'Trang chủ'),
      (Icons.groups_outlined, Icons.groups_rounded, 'Nhóm'),
      (null, null, 'Giỏ hàng'),
      (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Đơn hàng'),
      (Icons.person_outline_rounded, Icons.person_rounded, 'Tài khoản'),
    ];

    final body = IndexedStack(index: _index, children: pages);

    if (isWide(context)) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: _select,
              labelType: NavigationRailLabelType.all,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Icon(Icons.shopping_basket_rounded, color: AppColors.primary, size: 36),
              ),
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                    icon: d.$1 == null ? cartIcon(false) : Icon(d.$1),
                    selectedIcon: d.$2 == null ? cartIcon(true) : Icon(d.$2),
                    label: Text(d.$3),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        destinations: [
          for (final d in destinations)
            NavigationDestination(
              icon: d.$1 == null ? cartIcon(false) : Icon(d.$1),
              selectedIcon: d.$2 == null ? cartIcon(true) : Icon(d.$2),
              label: d.$3,
            ),
        ],
      ),
    );
  }
}
