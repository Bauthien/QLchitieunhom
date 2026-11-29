import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/realtime_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/services/order_service.dart';
import '../../../widgets/common.dart';
import '../../../widgets/pagination_bar.dart';
import '../../shared/order_detail_screen.dart';

/// [CHỨC NĂNG] Đơn hàng của tôi + tìm kiếm đơn hàng (theo mã đơn / tên sản phẩm), lọc trạng thái, phân trang.
class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => MyOrdersScreenState();
}

class MyOrdersScreenState extends State<MyOrdersScreen> {
  final _service = OrderService();
  final _search = TextEditingController();
  Timer? _debounce;
  late Future<Paged<Order>> _future;
  String? _status;
  int _page = 1;
  StreamSubscription<RealtimeEvent>? _realtime;

  @override
  void initState() {
    super.initState();
    _load();
    // Đơn của mình đổi trạng thái (admin xác nhận, giao hàng...) thì danh sách cập nhật ngay
    _realtime = RealtimeService.instance.events.where((e) => e.isOrder).listen((_) {
      if (mounted) reload();
    });
  }

  @override
  void dispose() {
    _realtime?.cancel();
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _load() => _future = _service.myOrders(search: _search.text.trim(), status: _status, page: _page, pageSize: 8);
  void reload() => setState(_load);

  Future<void> _open(Order o) async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: o.id)));
    if (changed == true) reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: const Text('Đơn hàng của tôi'), automaticallyImplyLeading: false),
      body: ResponsiveCenter(
        maxWidth: 900,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                controller: _search,
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(
                    const Duration(milliseconds: 400),
                    () => setState(() {
                      _page = 1;
                      _load();
                    }),
                  );
                },
                decoration: const InputDecoration(hintText: 'Tìm theo mã đơn hoặc tên sản phẩm', prefixIcon: Icon(Icons.search_rounded)),
              ),
            ),
            StatusFilterBar(
              extra: const [('ReturnRequested', 'Đang chờ trả hàng'), ('ReturnRejected', 'Trả hàng thất bại'), ('RefundPending', 'Chờ hoàn tiền')],
              selected: _status,
              onChanged: (s) => setState(() {
                _status = s;
                _page = 1;
                _load();
              }),
            ),
            Expanded(
              child: FutureBuilder<Paged<Order>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.hasError) return ErrorView(error: snap.error!, onRetry: reload);
                  if (!snap.hasData) return const LoadingView();
                  final data = snap.data!;
                  if (data.items.isEmpty) {
                    return const EmptyView(
                      icon: Icons.receipt_long_outlined,
                      title: 'Chưa có đơn hàng nào',
                      message: 'Các đơn bạn đặt sẽ xuất hiện ở đây',
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: () async => reload(),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        for (final o in data.items) ...[OrderCard(order: o, onTap: () => _open(o)), const SizedBox(height: 10)],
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
                    ),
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

/// Thanh chip lọc trạng thái đơn hàng (dùng chung cho member + admin).
class StatusFilterBar extends StatelessWidget {
  final String? selected;
  final ValueChanged<String?> onChanged;

  /// Thêm chip lọc riêng (admin: "Yêu cầu trả hàng", "Chờ hoàn tiền"): (mã, nhãn).
  final List<(String, String)> extra;

  /// Số hiện cạnh nhãn chip (VD: số đơn chờ xác nhận).
  final Map<String, int> counts;
  const StatusFilterBar({super.key, required this.selected, required this.onChanged, this.extra = const [], this.counts = const {}});

  @override
  Widget build(BuildContext context) {
    final statuses = <String?>[null, 'Pending', 'Confirmed', 'Shipping', 'Completed', 'Cancelled', 'Returned', ...extra.map((e) => e.$1)];
    String label(String s) {
      final base = extra.where((e) => e.$1 == s).map((e) => e.$2).firstOrNull ?? OrderStatusInfo.of(s).label;
      final n = counts[s] ?? 0;
      return n > 0 ? '$base ($n)' : base;
    }

    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: statuses.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final s = statuses[i];
          return Center(
            child: FilterPill(label: s == null ? 'Tất cả' : label(s), selected: selected == s, onTap: () => onChanged(s)),
          );
        },
      ),
    );
  }
}

/// Thẻ đơn hàng trong danh sách (dùng chung cho member + admin).
class OrderCard extends StatelessWidget {
  final Order order;
  final VoidCallback onTap;
  final bool showCustomer;
  /// Nút thao tác nhanh ở cuối thẻ (admin: chuyển sang bước tiếp theo).
  final Widget? action;
  const OrderCard({super.key, required this.order, required this.onTap, this.showCustomer = false, this.action});

  @override
  Widget build(BuildContext context) {
    final o = order;
    final pm = PaymentMethodInfo.of(o.paymentMethod);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.receipt_rounded, color: AppColors.primary, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      o.code,
                      style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
                    ),
                  ),
                  StatusChip(o.status),
                ],
              ),
              const SizedBox(height: 8),
              if (showCustomer)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('${o.receiverName} · ${o.phone}', style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              if (o.items.isNotEmpty)
                Text(
                  o.items.map((i) => '${i.productName} ×${i.quantity}').join(', '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(pm.icon, size: 16, color: AppColors.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    o.isPaid ? 'Đã thanh toán' : 'Chưa thanh toán',
                    style: TextStyle(fontSize: 12, color: o.isPaid ? AppColors.success : AppColors.warning, fontWeight: FontWeight.w600),
                  ),
                  if (o.groupName != null) ...[
                    const SizedBox(width: 10),
                    Icon(Icons.groups_rounded, size: 16, color: AppColors.textSecondary),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        o.groupName!,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                  const Spacer(),
                  Text(
                    Fmt.money(o.totalAmount),
                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.accent, fontSize: 16),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(Fmt.dateTime(o.createdAt), style: TextStyle(fontSize: 12, color: AppColors.textHint)),
                  const Spacer(),
                  if (o.returnStatus == 'Requested')
                    const Pill(text: 'Yêu cầu trả hàng', color: AppColors.warning, icon: Icons.assignment_return_rounded)
                  else if (o.returnStatus == 'Rejected')
                    const Pill(text: 'Trả hàng thất bại', color: AppColors.danger, icon: Icons.assignment_late_rounded)
                  else if (o.refundStatus == 'Pending')
                    const Pill(text: 'Chờ hoàn tiền', color: AppColors.warning, icon: Icons.currency_exchange_rounded)
                  else if (o.refundStatus == 'Refunded')
                    const Pill(text: 'Đã hoàn tiền', color: AppColors.success, icon: Icons.currency_exchange_rounded),
                ],
              ),
              if (action != null) ...[const SizedBox(height: 10), Align(alignment: Alignment.centerRight, child: action!)],
            ],
          ),
        ),
      ),
    );
  }
}
