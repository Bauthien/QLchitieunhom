import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/network/realtime_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/services/group_service.dart';
import '../../../widgets/common.dart';

/// [MEMBER] Thống kê thu chi của nhóm theo ngày / tuần / tháng / năm:
/// biểu đồ đường thu - chi, tổng thu, tổng chi, chi theo danh mục, ai đã trả hộ bao nhiêu.
/// Chi = đơn hàng của nhóm + khoản chi tự ghi. Thu = khoản thu tự ghi + tiền nạp quỹ.
class GroupStatsScreen extends StatefulWidget {
  final int groupId;
  const GroupStatsScreen({super.key, required this.groupId});

  @override
  State<GroupStatsScreen> createState() => _GroupStatsScreenState();
}

class _GroupStatsScreenState extends State<GroupStatsScreen> {
  static const _periods = [('day', 'Ngày'), ('week', 'Tuần'), ('month', 'Tháng'), ('year', 'Năm')];
  static const _incomeColor = AppColors.success;
  static const _expenseColor = AppColors.accent;

  final _service = GroupService();
  late Future<GroupStats> _future;
  String _period = 'month';
  DateTime _ref = DateTime(DateTime.now().year, DateTime.now().month);
  StreamSubscription<RealtimeEvent>? _realtime;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime = RealtimeService.instance.events.where((e) => e.touchesGroup(widget.groupId)).listen((_) {
      if (mounted) setState(_load);
    });
  }

  @override
  void dispose() {
    _realtime?.cancel();
    super.dispose();
  }

  void _load() => _future = _service.stats(widget.groupId, period: _period, year: _ref.year, month: _ref.month);

  /// Lùi / tiến kỳ: theo ngày, tuần thì đổi tháng; theo tháng, năm thì đổi năm.
  void _shift(int delta) => setState(() {
    _ref = (_period == 'day' || _period == 'week') ? DateTime(_ref.year, _ref.month + delta) : DateTime(_ref.year + delta, _ref.month);
    _load();
  });

  String get _rangeLabel => switch (_period) {
    'day' => 'Từng ngày tháng ${_ref.month}/${_ref.year}',
    'week' => '8 tuần gần nhất đến tháng ${_ref.month}/${_ref.year}',
    'year' => '5 năm ${_ref.year - 4} – ${_ref.year}',
    _ => '12 tháng năm ${_ref.year}',
  };

  bool get _canGoNext {
    final now = DateTime.now();
    return (_period == 'day' || _period == 'week')
        ? DateTime(_ref.year, _ref.month).isBefore(DateTime(now.year, now.month))
        : _ref.year < now.year;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: const Text('Thống kê thu chi')),
      body: ResponsiveCenter(
        maxWidth: 960,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<String>(
              segments: [for (final p in _periods) ButtonSegment(value: p.$1, label: Text(p.$2))],
              selected: {_period},
              showSelectedIcon: false, // điện thoại hẹp: dấu tích làm chữ "Tháng" bị gãy dòng
              onSelectionChanged: (v) => setState(() {
                _period = v.first;
                _load();
              }),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                IconButton.outlined(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left_rounded)),
                Expanded(
                  child: Text(
                    _rangeLabel,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
                  ),
                ),
                IconButton.outlined(onPressed: _canGoNext ? () => _shift(1) : null, icon: const Icon(Icons.chevron_right_rounded)),
              ],
            ),
            const SizedBox(height: 12),
            FutureBuilder<GroupStats>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) return ErrorView(error: snap.error!, onRetry: () => setState(_load));
                if (!snap.hasData) return const SizedBox(height: 300, child: LoadingView());
                final s = snap.data!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _totals(s),
                    const SizedBox(height: 12),
                    _lineChart(s),
                    const SectionTitle('Chi theo danh mục'),
                    _categoryCard(s),
                    const SectionTitle('Ai đã trả hộ nhiều nhất'),
                    _memberCard(s),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _totals(GroupStats s) {
    Widget tile(String label, double v, Color color, IconData icon) => Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 6),
              // Số dài (VD -2.328.000 ₫) thì thu nhỏ cho vừa ô, không xuống dòng
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  Fmt.money(v),
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: color),
                ),
              ),
              Text(label, style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
    final diff = s.totalIncome - s.totalExpense;
    return Row(
      children: [
        tile('Tổng thu', s.totalIncome, _incomeColor, Icons.south_west_rounded),
        const SizedBox(width: 10),
        tile('Tổng chi', s.totalExpense, _expenseColor, Icons.north_east_rounded),
        const SizedBox(width: 10),
        tile('Chênh lệch', diff, diff >= 0 ? AppColors.success : AppColors.danger, Icons.balance_rounded),
      ],
    );
  }

  /// Biểu đồ đường: một đường thu (xanh), một đường chi (cam).
  Widget _lineChart(GroupStats s) {
    final maxV = s.series.fold<double>(0, (m, p) => math.max(m, math.max(p.income, p.expense)));
    // Trục dọc chia theo mốc tròn (1, 2, 5 × 10^n), khoảng 4-6 vạch
    var step = 50000.0;
    for (final c in [50000.0, 100000.0, 200000.0, 500000.0, 1000000.0, 2000000.0, 5000000.0, 10000000.0, 20000000.0, 50000000.0]) {
      step = c;
      if (maxV * 1.1 / c <= 6) break;
    }
    final top = maxV <= 0 ? step * 4 : ((maxV * 1.1) / step).ceil() * step;
    final labelEvery = math.max(1, (s.series.length / 8).ceil()); // tối đa ~8 nhãn trục ngang cho đỡ chồng chữ
    // Kỳ chưa tới (VD tháng 12 khi mới tháng 11) chưa có số: không vẽ, tránh đường tụt về 0 gây hiểu lầm
    final now = DateTime.now();
    final shown = s.series.where((p) => !p.from.isAfter(now)).length;
    LineChartBarData line(List<double> values, Color color) => LineChartBarData(
      spots: [for (var i = 0; i < values.length && i < math.max(shown, 1); i++) FlSpot(i.toDouble(), values[i])],
      color: color,
      barWidth: 3,
      isCurved: s.series.length <= 12, // nhiều điểm (theo ngày) thì vẽ đường gấp khúc cho dễ đọc
      preventCurveOverShooting: true,
      dotData: FlDotData(show: s.series.length <= 12),
      belowBarData: BarAreaData(show: true, color: color.withValues(alpha: 0.08)),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Biểu đồ thu chi',
                  style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
                ),
                const Spacer(),
                _legend('Thu', _incomeColor),
                const SizedBox(width: 12),
                _legend('Chi', _expenseColor),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 240,
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: top,
                  minX: 0,
                  maxX: (s.series.length - 1).toDouble(),
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: step,
                    getDrawingHorizontalLine: (_) => FlLine(color: AppColors.border, strokeWidth: 1),
                  ),
                  borderData: FlBorderData(show: false),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => AppColors.navy,
                      fitInsideHorizontally: true, // không tràn ra ngoài màn hình hẹp
                      fitInsideVertically: true,
                      getTooltipItems: (spots) => [
                        for (final sp in spots)
                          LineTooltipItem(
                            '${sp.barIndex == 0 ? 'Thu' : 'Chi'} ${s.series[sp.x.toInt()].label}: ${Fmt.money(sp.y)}',
                            const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                      ],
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
                        interval: 1,
                        reservedSize: 26,
                        getTitlesWidget: (v, _) {
                          final i = v.toInt();
                          if (i < 0 || i >= s.series.length || i % labelEvery != 0) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(s.series[i].label, style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
                          );
                        },
                      ),
                    ),
                  ),
                  lineBarsData: [
                    line([for (final p in s.series) p.income], _incomeColor),
                    line([for (final p in s.series) p.expense], _expenseColor),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _legend(String text, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 4,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      ),
      const SizedBox(width: 4),
      Text(text, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
    ],
  );

  Widget _categoryCard(GroupStats s) {
    if (s.byCategory.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text('Chưa có khoản chi nào trong khoảng này', textAlign: TextAlign.center),
        ),
      );
    }
    final total = s.byCategory.fold<double>(0, (a, e) => a + e.value);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            for (var i = 0; i < s.byCategory.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: AppColors.palette[i % AppColors.palette.length], shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(s.byCategory[i].key)),
                        Text(
                          '${(s.byCategory[i].value / total * 100).toStringAsFixed(0)}%  ',
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                        Text(Fmt.money(s.byCategory[i].value), style: const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: s.byCategory[i].value / total,
                        minHeight: 6,
                        backgroundColor: AppColors.primarySoft,
                        color: AppColors.palette[i % AppColors.palette.length],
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

  Widget _memberCard(GroupStats s) {
    if (s.byMember.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text('Chưa ai trả hộ khoản nào trong khoảng này', textAlign: TextAlign.center),
        ),
      );
    }
    final maxPaid = s.byMember.first.paid;
    return Card(
      child: Column(
        children: [
          for (final m in s.byMember)
            ListTile(
              leading: UserAvatar(
                name: m.name,
                initials: m.name.trim().isEmpty ? '?' : m.name.trim().split(' ').last[0].toUpperCase(),
                radius: 18,
              ),
              title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: maxPaid > 0 ? m.paid / maxPaid : 0,
                  minHeight: 6,
                  backgroundColor: AppColors.primarySoft,
                  color: AppColors.primary,
                ),
              ),
              trailing: Text(Fmt.money(m.paid), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
        ],
      ),
    );
  }
}
