import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../data/services/admin_service.dart';
import '../../data/services/order_service.dart';
import '../../widgets/app_image.dart';
import '../../widgets/common.dart';
import '../member/cart/payment_screen.dart';

/// [DÙNG CHUNG] Chi tiết đơn hàng.
/// - Member: xem, hủy đơn (khi đang chờ), thanh toán online nếu chưa trả.
/// - Admin (isAdmin = true): cập nhật trạng thái đơn hàng.
class OrderDetailScreen extends StatefulWidget {
  final int orderId;
  final bool isAdmin;
  const OrderDetailScreen({super.key, required this.orderId, this.isAdmin = false});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  final _orders = OrderService();
  final _admin = AdminService();
  late Future<Order> _future;
  bool _changed = false;
  Timer? _autoRefresh;

  @override
  void initState() {
    super.initState();
    _future = _orders.order(widget.orderId);
    // Người khác (Admin hoặc khách) đổi trạng thái thì màn hình này tự cập nhật sau tối đa 10 giây
    _autoRefresh = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) _reload();
    });
  }

  @override
  void dispose() {
    _autoRefresh?.cancel();
    super.dispose();
  }

  void _reload() => setState(() => _future = _orders.order(widget.orderId));

  Future<void> _cancel() async {
    final ok = await confirmDialog(context, title: 'Hủy đơn hàng', message: 'Bạn chắc chắn muốn hủy đơn hàng này?', confirmText: 'Hủy đơn', danger: true);
    if (!ok || !mounted) return;
    if (await runAction(context, () => _orders.cancel(widget.orderId), success: 'Đã hủy đơn hàng')) {
      _changed = true;
      _reload();
    }
  }

  Future<void> _setStatus(String status) async {
    final info = OrderStatusInfo.of(status);
    final ok = await confirmDialog(context,
        title: 'Cập nhật trạng thái',
        message: 'Chuyển đơn hàng sang "${info.label}"?',
        danger: status == 'Cancelled');
    if (!ok || !mounted) return;
    if (await runAction(context, () => _admin.updateOrderStatus(widget.orderId, status), success: 'Đã cập nhật: ${info.label}')) {
      _changed = true;
      _reload();
    }
  }

  Future<void> _pay(Order o) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PaymentScreen(order: o)));
    _changed = true;
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Chi tiết đơn hàng')),
        body: FutureBuilder<Order>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
            if (!snap.hasData) return const LoadingView();
            final o = snap.data!;
            return ResponsiveCenter(
              maxWidth: 860,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                _header(o),
                const SizedBox(height: 14),
                _timeline(o),
                const SizedBox(height: 14),
                _infoCard(o),
                const SizedBox(height: 14),
                _itemsCard(o),
                const SizedBox(height: 14),
                _actions(o),
                const SizedBox(height: 24),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _header(Order o) {
    final info = OrderStatusInfo.of(o.status);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [info.color, info.color.withValues(alpha: 0.75)]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(children: [
        Icon(info.icon, color: Colors.white, size: 40),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(info.label, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('Mã đơn: ${o.code}', style: const TextStyle(color: Colors.white)),
            Text('Đặt lúc ${Fmt.dateTime(o.createdAt)}', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12)),
          ]),
        ),
      ]),
    );
  }

  Widget _timeline(Order o) {
    if (o.status == 'Cancelled') return const SizedBox.shrink();
    final current = OrderStatusInfo.order.indexOf(o.status);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Row(children: [
          for (var i = 0; i < OrderStatusInfo.order.length; i++) ...[
            Expanded(
              child: Column(children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: i <= current ? AppColors.primary : AppColors.border,
                  child: Icon(OrderStatusInfo.of(OrderStatusInfo.order[i]).icon, size: 16, color: Colors.white),
                ),
                const SizedBox(height: 6),
                Text(OrderStatusInfo.of(OrderStatusInfo.order[i]).label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: i == current ? FontWeight.w800 : FontWeight.w500,
                        color: i <= current ? AppColors.navy : AppColors.textHint)),
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _infoCard(Order o) {
    final pm = PaymentMethodInfo.of(o.paymentMethod);
    Widget row(IconData icon, String label, Widget value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: AppColors.textSecondary),
            const SizedBox(width: 10),
            SizedBox(width: 110, child: Text(label, style: const TextStyle(color: AppColors.textSecondary))),
            Expanded(child: value),
          ]),
        );
    Text v(String s) => Text(s, style: const TextStyle(fontWeight: FontWeight.w600));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Thông tin nhận hàng', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy)),
          const SizedBox(height: 8),
          if (widget.isAdmin) row(Icons.account_circle_outlined, 'Khách hàng', v('${o.userName} (${o.userEmail})')),
          row(Icons.person_outline, 'Người nhận', v(o.receiverName)),
          row(Icons.phone_outlined, 'Điện thoại', v(o.phone)),
          row(Icons.location_on_outlined, 'Địa chỉ', v(o.address)),
          if (o.note?.isNotEmpty == true) row(Icons.sticky_note_2_outlined, 'Ghi chú', v(o.note!)),
          if (o.groupName != null) row(Icons.groups_outlined, 'Chi tiêu nhóm', v(o.groupName!)),
          const Divider(height: 24),
          row(pm.icon, 'Thanh toán', v(pm.label)),
          row(Icons.receipt_long_outlined, 'Trạng thái TT',
              Align(
                alignment: Alignment.centerLeft,
                child: o.isPaid
                    ? Pill(text: 'Đã thanh toán${o.paidAt != null ? ' · ${Fmt.dateTime(o.paidAt!)}' : ''}', color: AppColors.success, icon: Icons.check_circle)
                    : const Pill(text: 'Chưa thanh toán', color: AppColors.warning, icon: Icons.schedule),
              )),
        ]),
      ),
    );
  }

  Widget _itemsCard(Order o) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Sản phẩm (${o.itemCount})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy)),
          const SizedBox(height: 8),
          for (final i in o.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                AppImage(url: i.productImage, seed: i.productName, icon: productIcon(i.productName), width: 56, height: 56, radius: BorderRadius.circular(10)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(i.productName, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text('${Fmt.money(i.unitPrice)} × ${i.quantity}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  ]),
                ),
                Text(Fmt.money(i.lineTotal), style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          const Divider(height: 24),
          Row(children: [
            const Expanded(child: Text('Tổng cộng', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            Text(Fmt.money(o.totalAmount), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.accent)),
          ]),
        ]),
      ),
    );
  }

  Widget _actions(Order o) {
    if (widget.isAdmin) {
      const next = {
        'Pending': ['Confirmed', 'Cancelled'],
        'Confirmed': ['Shipping', 'Cancelled'],
        'Shipping': ['Completed', 'Cancelled'],
      };
      final options = next[o.status] ?? [];
      if (options.isEmpty) return const SizedBox.shrink();
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Cập nhật trạng thái', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy)),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final s in options)
                s == 'Cancelled'
                    ? OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                        onPressed: () => _setStatus(s),
                        icon: Icon(OrderStatusInfo.of(s).icon),
                        label: Text(OrderStatusInfo.of(s).label),
                      )
                    : FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: OrderStatusInfo.of(s).color),
                        onPressed: () => _setStatus(s),
                        icon: Icon(OrderStatusInfo.of(s).icon),
                        label: Text('Chuyển sang: ${OrderStatusInfo.of(s).label}'),
                      ),
            ]),
          ]),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (o.canPayOnline)
        PrimaryButton(label: 'Thanh toán ngay', icon: Icons.qr_code_scanner_rounded, color: AppColors.accent, onPressed: () => _pay(o)),
      if (o.status == 'Pending' && !o.isPaid) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
          onPressed: _cancel,
          icon: const Icon(Icons.cancel_outlined),
          label: const Text('Hủy đơn hàng'),
        ),
      ],
    ]);
  }
}
