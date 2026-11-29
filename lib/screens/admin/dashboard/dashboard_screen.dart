import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/services/admin_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../widgets/common.dart';
import '../admin_shell.dart';
import '../../shared/notifications_screen.dart';
import '../system/web_update_dialog.dart';

/// [ADMIN] Tổng quan: số liệu, doanh thu 7 ngày, đơn theo trạng thái.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => DashboardScreenState();
}

class DashboardScreenState extends State<DashboardScreen> {
  final _service = AdminService();
  late Future<AdminStats> _future;

  @override
  void initState() {
    super.initState();
    _future = _service.stats();
  }

  void reload() => setState(() => _future = _service.stats());

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user!;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Tổng quan'),
            Text(
              'Xin chào, ${user.fullName}',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        actions: [
          const NotificationBell(isAdmin: true),
          if (kIsWeb)
            IconButton(
              tooltip: 'Cập nhật app từ code mới',
              onPressed: () => showWebUpdateDialog(context),
              icon: const Icon(Icons.system_update_alt_rounded),
            ),
          IconButton(tooltip: 'Làm mới', onPressed: reload, icon: const Icon(Icons.refresh_rounded)),
          const SizedBox(width: 8),
          const HomeButton(),
        ],
      ),
      body: FutureBuilder<AdminStats>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return ErrorView(error: snap.error!, onRetry: reload);
          if (!snap.hasData) return const LoadingView();
          final s = snap.data!;
          return RefreshIndicator(
            onRefresh: () async => reload(),
            child: ResponsiveCenter(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _revenueBanner(s),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, c) {
                      final cols = c.maxWidth >= 900 ? 5 : (c.maxWidth >= 560 ? 3 : 2);
                      final cards = [
                        _StatCard(
                          'Đơn chờ xác nhận',
                          '${s.pendingOrders}',
                          Icons.hourglass_top_rounded,
                          AppColors.warning,
                          () => AdminShell.goToTab(context, AdminShell.tabOrders),
                        ),
                        _StatCard(
                          'Tổng đơn hàng',
                          '${s.orders}',
                          Icons.receipt_long_rounded,
                          AppColors.primary,
                          () => AdminShell.goToTab(context, AdminShell.tabOrders),
                        ),
                        _StatCard(
                          'Sản phẩm',
                          '${s.products}',
                          Icons.inventory_2_rounded,
                          AppColors.purple,
                          () => AdminShell.goToTab(context, AdminShell.tabProducts),
                        ),
                        _StatCard(
                          'Danh mục',
                          '${s.categories}',
                          Icons.category_rounded,
                          AppColors.success,
                          () => AdminShell.goToTab(context, AdminShell.tabCategories),
                        ),
                        _StatCard(
                          'Người dùng',
                          '${s.users}',
                          Icons.people_alt_rounded,
                          AppColors.accent,
                          () => AdminShell.goToTab(context, AdminShell.tabUsers),
                        ),
                      ];
                      return GridView.count(
                        crossAxisCount: cols,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 1.45,
                        children: cards,
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  _revenueChart(s),
                  const SizedBox(height: 14),
                  _statusCard(s),
                  if (s.lowStock > 0) ...[
                    const SizedBox(height: 14),
                    Card(
                      color: AppColors.accentSoft,
                      child: ListTile(
                        leading: const Icon(Icons.warning_amber_rounded, color: AppColors.accent),
                        title: Text('${s.lowStock} sản phẩm sắp hết hàng (≤ 5)'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => AdminShell.goToTab(context, AdminShell.tabProducts),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _revenueBanner(AdminStats s) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(gradient: AppColors.headerGradient, borderRadius: BorderRadius.circular(20)),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tổng doanh thu', style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
              const SizedBox(height: 4),
              FittedBox(
                child: Text(
                  Fmt.money(s.revenue),
                  style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Từ ${s.orders - (s.byStatus['Cancelled'] ?? 0) - (s.byStatus['Returned'] ?? 0)} đơn hàng hợp lệ',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
          child: const Icon(Icons.trending_up_rounded, color: Colors.white, size: 36),
        ),
      ],
    ),
  );

  Widget _revenueChart(AdminStats s) {
    final maxY = s.last7Days.fold<double>(0, (m, e) => e.revenue > m ? e.revenue : m);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Doanh thu 7 ngày gần nhất',
              style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 200,
              child: BarChart(
                BarChartData(
                  maxY: maxY == 0 ? 100000 : maxY * 1.25,
                  borderData: FlBorderData(show: false),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(color: AppColors.border, strokeWidth: 1),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => AppColors.navy,
                      getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                        '${Fmt.money(rod.toY)}\n${s.last7Days[group.x].orders} đơn',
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
                        getTitlesWidget: (v, _) => Text(Fmt.compact(v), style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (v, _) {
                          final d = s.last7Days[v.toInt()].date;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('${d.day}/${d.month}', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < s.last7Days.length; i++)
                      BarChartGroupData(
                        x: i,
                        barRods: [
                          BarChartRodData(
                            toY: s.last7Days[i].revenue,
                            width: 22,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                            gradient: AppColors.primaryGradient,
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

  Widget _statusCard(AdminStats s) {
    final total = s.byStatus.values.fold<int>(0, (a, b) => a + b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Đơn hàng theo trạng thái',
              style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
            ),
            const SizedBox(height: 12),
            for (final st in [...OrderStatusInfo.order, 'Cancelled', 'Returned'])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(width: 130, child: StatusChip(st)),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: total == 0 ? 0 : (s.byStatus[st] ?? 0) / total,
                          minHeight: 8,
                          backgroundColor: AppColors.background,
                          color: OrderStatusInfo.of(st).color,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${s.byStatus[st] ?? 0}',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _StatCard(this.label, this.value, this.icon, this.color, this.onTap);

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, color: color, size: 22),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.navy),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
