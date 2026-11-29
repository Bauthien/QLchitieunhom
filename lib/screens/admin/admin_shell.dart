import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/network/realtime_service.dart';
import '../../core/theme/app_colors.dart';
import '../../providers/theme_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/common.dart';
import '../shared/order_detail_screen.dart';
import '../shared/profile_screen.dart';
import 'categories/category_list_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'orders/admin_order_list_screen.dart';
import 'products/product_list_screen.dart';
import 'users/user_list_screen.dart';

/// Khung điều hướng cho ROLE ADMIN.
/// Web: menu bên trái (mở rộng). Mobile: thanh điều hướng dưới.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  static void goToTab(BuildContext context, int index) => context.findAncestorStateOfType<_AdminShellState>()?._select(index);

  static const tabDashboard = 0, tabCategories = 1, tabProducts = 2, tabOrders = 3, tabUsers = 4, tabProfile = 5;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _index = 0;
  final _dashKey = GlobalKey<DashboardScreenState>();
  final _ordersKey = GlobalKey<AdminOrderListScreenState>();
  StreamSubscription<RealtimeEvent>? _realtime;

  @override
  void initState() {
    super.initState();
    // Realtime: báo ngay cho Admin khi có đơn mới, khách hủy đơn hoặc yêu cầu trả hàng
    _realtime = RealtimeService.instance.events.where((e) => e.isOrder).listen((e) {
      final text = switch (e.action) {
        'created' => 'Có đơn hàng mới ${e.orderCode}',
        'return-requested' => 'Khách yêu cầu trả hàng đơn ${e.orderCode}',
        'paid' => 'Đơn ${e.orderCode} vừa được thanh toán',
        _ => null,
      };
      if (text == null || !mounted) return;
      _dashKey.currentState?.reload();
      if (context.read<ThemeProvider>().showPopups) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(text),
            backgroundColor: AppColors.navy,
            action: SnackBarAction(
              label: 'Xem',
              textColor: Colors.white,
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: e.orderId!, isAdmin: true))),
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
    if (i == AdminShell.tabDashboard) _dashKey.currentState?.reload();
    if (i == AdminShell.tabOrders) _ordersKey.currentState?.reload(); // luôn lấy trạng thái đơn mới nhất
  }

  static const _items = [
    (Icons.dashboard_outlined, Icons.dashboard_rounded, 'Tổng quan'),
    (Icons.category_outlined, Icons.category_rounded, 'Danh mục'),
    (Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Sản phẩm'),
    (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Đơn hàng'),
    (Icons.manage_accounts_outlined, Icons.manage_accounts_rounded, 'Người dùng'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Tài khoản'),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardScreen(key: _dashKey),
      const CategoryListScreen(),
      const ProductListScreen(),
      AdminOrderListScreen(key: _ordersKey),
      const UserListScreen(),
      const ProfileScreen(),
    ];
    final body = IndexedStack(index: _index, children: pages);

    if (isWide(context)) {
      final user = context.watch<AuthProvider>().user!;
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              extended: MediaQuery.sizeOf(context).width >= 1200,
              minExtendedWidth: 220,
              selectedIndex: _index,
              onDestinationSelected: _select,
              labelType: MediaQuery.sizeOf(context).width >= 1200 ? NavigationRailLabelType.none : NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(14)),
                      child: const Icon(Icons.admin_panel_settings_rounded, color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'ADMIN',
                      style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy, letterSpacing: 1.2, fontSize: 12),
                    ),
                  ],
                ),
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: UserAvatar(name: user.fullName, initials: user.initials, url: user.avatarUrl, radius: 18),
                  ),
                ),
              ),
              destinations: [
                for (final d in _items) NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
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
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        destinations: [for (final d in _items) NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3)],
      ),
    );
  }
}
