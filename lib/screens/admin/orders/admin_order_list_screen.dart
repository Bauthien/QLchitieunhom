import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/services/admin_service.dart';
import '../../../widgets/common.dart';
import '../../../widgets/pagination_bar.dart';
import '../../member/orders/my_orders_screen.dart' show OrderCard, StatusFilterBar;
import '../../shared/order_detail_screen.dart';

/// [ADMIN] Quản lý đơn hàng: danh sách (phân trang), tìm kiếm, lọc theo trạng thái và theo ngày.
/// Bấm vào đơn để cập nhật trạng thái.
class AdminOrderListScreen extends StatefulWidget {
  const AdminOrderListScreen({super.key});

  @override
  State<AdminOrderListScreen> createState() => AdminOrderListScreenState();
}

class AdminOrderListScreenState extends State<AdminOrderListScreen> {
  final _service = AdminService();
  final _search = TextEditingController();
  Timer? _debounce;
  Timer? _autoRefresh;
  late Future<Paged<Order>> _future;
  String? _status;
  DateTimeRange? _range;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    // Tự tải lại danh sách mỗi 15 giây để thấy đơn mới, trạng thái mới mà không cần tải lại trang
    _autoRefresh = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && TickerMode.valuesOf(context).enabled) _reload();
    });
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _autoRefresh?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _load() => _future = _service.orders(
        search: _search.text.trim(),
        status: _status,
        from: _range?.start,
        to: _range?.end,
        page: _page,
        pageSize: 10,
      );

  /// Gọi từ AdminShell khi Admin chuyển sang tab Đơn hàng.
  void reload() => _reload();

  void _reload({bool resetPage = false}) => setState(() {
        if (resetPage) _page = 1;
        _load();
      });

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      initialDateRange: _range,
      helpText: 'Lọc đơn hàng theo ngày',
      saveText: 'Áp dụng',
    );
    if (r != null) {
      _range = r;
      _reload(resetPage: true);
    }
  }

  Future<void> _open(Order o) async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: o.id, isAdmin: true)));
    if (changed == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quản lý đơn hàng'), automaticallyImplyLeading: false),
      body: ResponsiveCenter(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 400), () => _reload(resetPage: true));
                  },
                  decoration: const InputDecoration(hintText: 'Mã đơn, tên, SĐT, email...', prefixIcon: Icon(Icons.search_rounded)),
                ),
              ),
              const SizedBox(width: 10),
              _range == null
                  ? OutlinedButton.icon(onPressed: _pickRange, icon: const Icon(Icons.date_range_rounded), label: const Text('Lọc ngày'))
                  : InputChip(
                      avatar: const Icon(Icons.date_range_rounded, size: 18, color: AppColors.primaryDark),
                      label: Text('${Fmt.date(_range!.start)} - ${Fmt.date(_range!.end)}'),
                      onPressed: _pickRange,
                      onDeleted: () {
                        _range = null;
                        _reload(resetPage: true);
                      },
                    ),
            ]),
          ),
          StatusFilterBar(
            selected: _status,
            onChanged: (s) {
              _status = s;
              _reload(resetPage: true);
            },
          ),
          Expanded(
            child: FutureBuilder<Paged<Order>>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
                if (!snap.hasData) return const LoadingView();
                final data = snap.data!;
                if (data.items.isEmpty) return const EmptyView(icon: Icons.receipt_long_outlined, title: 'Không có đơn hàng phù hợp');
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), children: [
                    for (final o in data.items) ...[
                      OrderCard(order: o, showCustomer: true, onTap: () => _open(o)),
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
                  ]),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
