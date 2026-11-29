import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/network/realtime_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/models.dart';
import '../../data/services/admin_service.dart';
import '../../data/services/order_service.dart';
import '../../widgets/app_image.dart';
import '../../widgets/common.dart';
import '../../widgets/reason_dialog.dart';
import '../member/cart/payment_screen.dart';
import '../member/orders/return_request_screen.dart';

/// [DÙNG CHUNG] Chi tiết đơn hàng.
/// - Member: thanh toán online, hủy đơn có lý do (khi chưa giao), yêu cầu trả hàng (sau khi nhận, trong 7 ngày).
/// - Admin (isAdmin = true): cập nhật trạng thái, hủy đơn chờ xác nhận, duyệt trả hàng, xác nhận hoàn tiền.
/// Trạng thái đổi ở máy khác thì màn hình tự cập nhật ngay (realtime).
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
  StreamSubscription<RealtimeEvent>? _realtime;
  Timer? _fallback;

  @override
  void initState() {
    super.initState();
    _future = _orders.order(widget.orderId);
    // Người khác (Admin hoặc khách) đổi trạng thái đơn này thì màn hình cập nhật ngay
    _realtime = RealtimeService.instance.events.where((e) => e.isOrder && e.orderId == widget.orderId).listen((_) {
      if (mounted) _reload();
    });
    // Dự phòng khi mất kết nối realtime
    _fallback = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && !RealtimeService.instance.connected.value) _reload();
    });
  }

  @override
  void dispose() {
    _realtime?.cancel();
    _fallback?.cancel();
    super.dispose();
  }

  void _reload() => setState(() => _future = _orders.order(widget.orderId));

  /// Chạy thao tác, xong thì hiện NGAY đơn mới server trả về (không đọc lại, tránh thấy trạng thái cũ),
  /// nhờ vậy nút bước tiếp theo (Đang giao, Hoàn thành...) hiện ra liền.
  Future<void> _done(Future<Object?> Function() action, String message) async {
    Object? result;
    if (await runAction(context, () async => result = await action(), success: message)) {
      _changed = true;
      if (!mounted) return;
      setState(() => _future = result is Order ? Future.value(result as Order) : _orders.order(widget.orderId));
    }
  }

  /// Khách hủy đơn: chọn lý do. Đơn đã thanh toán thì báo trước sẽ được hoàn tiền.
  Future<void> _cancel(Order o) async {
    final reason = await askReason(
      context,
      title: 'Hủy đơn ${o.code}',
      message: o.isPaid
          ? (o.paymentMethod == 'FUND'
                ? 'Đơn đã trả bằng quỹ nhóm, hủy đơn thì ${Fmt.money(o.totalAmount)} được hoàn lại quỹ ngay.'
                : 'Đơn đã thanh toán, shop sẽ hoàn lại ${Fmt.money(o.totalAmount)} cho bạn.')
          : 'Vui lòng cho shop biết lý do hủy đơn:',
      presets: const [
        'Muốn đổi địa chỉ / số điện thoại nhận hàng',
        'Muốn thay đổi sản phẩm trong đơn',
        'Đặt nhầm hoặc đặt trùng đơn',
        'Tìm được chỗ khác rẻ hơn',
        'Không còn nhu cầu mua',
      ],
      confirmText: 'Hủy đơn',
    );
    if (reason == null || !mounted) return;
    await _done(() => _orders.cancel(widget.orderId, reason), 'Đã hủy đơn hàng');
  }

  Future<void> _requestReturn(Order o) async {
    final sent = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ReturnRequestScreen(order: o)));
    if (sent == true) {
      _changed = true;
      _reload();
    }
  }

  Future<void> _setStatus(String status) async {
    final info = OrderStatusInfo.of(status);
    if (status == 'Cancelled') {
      final reason = await askReason(
        context,
        title: 'Hủy đơn hàng',
        message: 'Khách hàng sẽ thấy lý do này:',
        presets: const ['Sản phẩm đã hết hàng', 'Không liên lạc được với khách hàng', 'Thông tin nhận hàng không hợp lệ'],
        confirmText: 'Hủy đơn',
      );
      if (reason == null || !mounted) return;
      return _done(() => _admin.updateOrderStatus(widget.orderId, status, reason: reason), 'Đã hủy đơn hàng');
    }
    final ok = await confirmDialog(context, title: 'Cập nhật trạng thái', message: 'Chuyển đơn hàng sang "${info.label}"?');
    if (!ok || !mounted) return;
    await _done(() => _admin.updateOrderStatus(widget.orderId, status), 'Đã cập nhật: ${info.label}');
  }

  Future<void> _approveReturn(Order o) async {
    final ok = await confirmDialog(
      context,
      title: 'Chấp nhận trả hàng',
      message: o.paymentMethod == 'FUND'
          ? 'Hàng được nhập lại kho, ${Fmt.money(o.totalAmount)} hoàn ngay vào quỹ nhóm.'
          : 'Hàng được nhập lại kho. Sau khi chuyển trả ${Fmt.money(o.totalAmount)} cho khách, bấm "Xác nhận đã hoàn tiền".',
    );
    if (!ok || !mounted) return;
    await _done(() => _admin.reviewReturn(widget.orderId, approve: true), 'Đã chấp nhận yêu cầu trả hàng');
  }

  Future<void> _rejectReturn() async {
    final note = await askReason(
      context,
      title: 'Từ chối trả hàng',
      message: 'Khách hàng sẽ thấy lý do này:',
      presets: const ['Sản phẩm không lỗi như mô tả', 'Ảnh minh chứng không rõ ràng', 'Sản phẩm đã qua sử dụng'],
      confirmText: 'Từ chối',
    );
    if (note == null || !mounted) return;
    await _done(() => _admin.reviewReturn(widget.orderId, approve: false, note: note), 'Đã từ chối yêu cầu trả hàng');
  }

  Future<void> _confirmRefund(Order o) async {
    final ok = await confirmDialog(
      context,
      title: 'Xác nhận hoàn tiền',
      message: 'Bạn đã chuyển trả ${Fmt.money(o.refundAmount ?? o.totalAmount)} cho khách?',
    );
    if (!ok || !mounted) return;
    await _done(() => _admin.confirmRefund(widget.orderId), 'Đã xác nhận hoàn tiền');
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
        appBar: AppBar(actions: const [HomeButton()], title: const Text('Chi tiết đơn hàng')),
        body: FutureBuilder<Order>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasError) return ErrorView(error: snap.error!, onRetry: _reload);
            if (!snap.hasData) return const LoadingView();
            final o = snap.data!;
            return ResponsiveCenter(
              maxWidth: 860,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _header(o),
                  const SizedBox(height: 14),
                  _timeline(o),
                  const SizedBox(height: 14),
                  _infoCard(o),
                  const SizedBox(height: 14),
                  _itemsCard(o),
                  const SizedBox(height: 14),
                  if (_hasAfterSale(o)) ...[_afterSaleCard(o), const SizedBox(height: 14)],
                  _actions(o),
                  const SizedBox(height: 24),
                ],
              ),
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
      child: Row(
        children: [
          Icon(info.icon, color: Colors.white, size: 40),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.label,
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text('Mã đơn: ${o.code}', style: const TextStyle(color: Colors.white)),
                Text('Đặt lúc ${Fmt.dateTime(o.createdAt)}', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _timeline(Order o) {
    if (o.status == 'Cancelled' || o.status == 'Returned') return const SizedBox.shrink();
    final current = OrderStatusInfo.order.indexOf(o.status);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        child: Row(
          children: [
            for (var i = 0; i < OrderStatusInfo.order.length; i++) ...[
              Expanded(
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: i <= current ? AppColors.primary : AppColors.border,
                      child: Icon(OrderStatusInfo.of(OrderStatusInfo.order[i]).icon, size: 16, color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      OrderStatusInfo.of(OrderStatusInfo.order[i]).label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: i == current ? FontWeight.w800 : FontWeight.w500,
                        color: i <= current ? AppColors.navy : AppColors.textHint,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoCard(Order o) {
    final pm = PaymentMethodInfo.of(o.paymentMethod);
    Widget row(IconData icon, String label, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          SizedBox(
            width: 110,
            child: Text(label, style: TextStyle(color: AppColors.textSecondary)),
          ),
          Expanded(child: value),
        ],
      ),
    );
    Text v(String s) => Text(s, style: const TextStyle(fontWeight: FontWeight.w600));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Thông tin nhận hàng',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
            ),
            const SizedBox(height: 8),
            if (widget.isAdmin) row(Icons.account_circle_outlined, 'Khách hàng', v('${o.userName} (${o.userEmail})')),
            row(Icons.person_outline, 'Người nhận', v(o.receiverName)),
            row(Icons.phone_outlined, 'Điện thoại', v(o.phone)),
            row(Icons.location_on_outlined, 'Địa chỉ', v(o.address)),
            if (o.note?.isNotEmpty == true) row(Icons.sticky_note_2_outlined, 'Ghi chú', v(o.note!)),
            if (o.groupName != null) row(Icons.groups_outlined, 'Chi tiêu nhóm', v(o.groupName!)),
            const Divider(height: 24),
            row(pm.icon, 'Thanh toán', v(pm.label)),
            row(
              Icons.receipt_long_outlined,
              'Trạng thái TT',
              Align(
                alignment: Alignment.centerLeft,
                child: o.isPaid
                    ? Pill(
                        text: 'Đã thanh toán${o.paidAt != null ? ' · ${Fmt.dateTime(o.paidAt!)}' : ''}',
                        color: AppColors.success,
                        icon: Icons.check_circle,
                      )
                    : const Pill(text: 'Chưa thanh toán', color: AppColors.warning, icon: Icons.schedule),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemsCard(Order o) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sản phẩm (${o.itemCount})',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
            ),
            const SizedBox(height: 8),
            for (final i in o.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    AppImage(
                      url: i.productImage,
                      seed: i.productName,
                      icon: productIcon(i.productName),
                      width: 56,
                      height: 56,
                      radius: BorderRadius.circular(10),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            i.productName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text('${Fmt.money(i.unitPrice)} × ${i.quantity}', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                        ],
                      ),
                    ),
                    Text(Fmt.money(i.lineTotal), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            const Divider(height: 24),
            Row(
              children: [
                const Expanded(
                  child: Text('Tổng cộng', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                Text(
                  Fmt.money(o.totalAmount),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.accent),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  bool _hasAfterSale(Order o) => o.cancelReason != null || o.returnStatus != null || o.refundStatus != null;

  /// Thông tin hủy đơn / trả hàng / hoàn tiền.
  Widget _afterSaleCard(Order o) {
    Widget line(String label, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: TextStyle(color: AppColors.textSecondary)),
          ),
          Expanded(child: value),
        ],
      ),
    );
    Text v(String s) => Text(s, style: const TextStyle(fontWeight: FontWeight.w600));
    Widget pill((String, Color) x, IconData icon) => Align(
      alignment: Alignment.centerLeft,
      child: Pill(text: x.$1, color: x.$2, icon: icon),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (o.cancelReason != null) ...[
              Text(
                'Thông tin hủy đơn',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
              ),
              const SizedBox(height: 6),
              line('Người hủy', v(o.cancelledBy == 'Admin' ? 'Shop (Admin)' : 'Khách hàng')),
              line('Lý do', v(o.cancelReason!)),
            ],
            if (o.returnStatus != null) ...[
              if (o.cancelReason != null) const Divider(height: 24),
              Text(
                'Yêu cầu trả hàng',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
              ),
              const SizedBox(height: 6),
              line('Trạng thái', pill(AfterSaleInfo.returnStatus(o.returnStatus!), Icons.assignment_return_rounded)),
              if (o.returnRequestedAt != null) line('Gửi lúc', v(Fmt.dateTime(o.returnRequestedAt!))),
              line('Lý do', v(o.returnReason ?? '')),
              if (o.returnImages.isNotEmpty)
                line(
                  'Ảnh',
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final url in o.returnImages)
                        InkWell(
                          onTap: () => showDialog(
                            context: context,
                            builder: (c) => Dialog(
                              child: InkWell(
                                onTap: () => Navigator.pop(c),
                                child: AppImage(url: url, fit: BoxFit.contain, radius: BorderRadius.circular(12)),
                              ),
                            ),
                          ),
                          child: AppImage(url: url, width: 72, height: 72, radius: BorderRadius.circular(10)),
                        ),
                    ],
                  ),
                ),
              if (o.returnNote != null) line('Phản hồi của shop', v(o.returnNote!)),
            ],
            if (o.refundStatus != null) ...[
              const Divider(height: 24),
              Text(
                'Hoàn tiền',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
              ),
              const SizedBox(height: 6),
              line(
                'Số tiền',
                Text(
                  Fmt.money(o.refundAmount ?? o.totalAmount),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.accent),
                ),
              ),
              line('Hoàn về', v(o.paymentMethod == 'FUND' ? 'Quỹ nhóm ${o.groupName ?? ''}' : 'Tài khoản / tiền mặt của khách')),
              line('Trạng thái', pill(AfterSaleInfo.refundStatus(o.refundStatus!), Icons.currency_exchange_rounded)),
              if (o.refundedAt != null) line('Hoàn lúc', v(Fmt.dateTime(o.refundedAt!))),
            ],
          ],
        ),
      ),
    );
  }

  Widget _hint(String text) => Card(
    color: AppColors.primarySoft,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: AppColors.primaryDark),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(color: AppColors.primaryDark)),
          ),
        ],
      ),
    ),
  );

  Widget _actions(Order o) {
    if (widget.isAdmin) {
      // Admin chỉ hủy được đơn đang chờ xác nhận; đơn đã xác nhận chỉ khách được hủy
      const next = {
        'Pending': ['Confirmed', 'Cancelled'],
        'Confirmed': ['Shipping'],
        'Shipping': ['Completed'],
      };
      final waitingPayment = !o.isPaid && (o.paymentMethod == 'VIETQR' || o.paymentMethod == 'VNPAY');
      // Đơn chuyển khoản chưa thanh toán: chỉ hủy được, chưa xác nhận được
      final options = (next[o.status] ?? []).where((s) => !(s == 'Confirmed' && waitingPayment)).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (o.returnStatus == 'Requested')
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Khách yêu cầu trả hàng',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: AppColors.success),
                          onPressed: () => _approveReturn(o),
                          icon: const Icon(Icons.check_circle_rounded),
                          label: const Text('Chấp nhận trả hàng'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                          onPressed: _rejectReturn,
                          icon: const Icon(Icons.block_rounded),
                          label: const Text('Từ chối'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (o.refundStatus == 'Pending')
            PrimaryButton(
              label: 'Xác nhận đã hoàn tiền ${Fmt.money(o.refundAmount ?? o.totalAmount)}',
              icon: Icons.currency_exchange_rounded,
              color: AppColors.success,
              onPressed: () => _confirmRefund(o),
            ),
          if (options.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Cập nhật trạng thái',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final s in options)
                          s == 'Cancelled'
                              ? OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                                  onPressed: () => _setStatus(s),
                                  icon: Icon(OrderStatusInfo.of(s).icon),
                                  label: const Text('Hủy đơn'),
                                )
                              : FilledButton.icon(
                                  style: FilledButton.styleFrom(backgroundColor: OrderStatusInfo.of(s).color),
                                  onPressed: () => _setStatus(s),
                                  icon: Icon(OrderStatusInfo.of(s).icon),
                                  label: Text('Chuyển sang: ${OrderStatusInfo.of(s).label}'),
                                ),
                      ],
                    ),
                    if (o.status == 'Confirmed') ...[
                      const SizedBox(height: 10),
                      Text(
                        'Đơn đã xác nhận thì chỉ khách hàng được hủy (kèm lý do).',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (o.canPayOnline)
          PrimaryButton(label: 'Thanh toán ngay', icon: Icons.qr_code_scanner_rounded, color: AppColors.accent, onPressed: () => _pay(o)),
        if (o.canCustomerCancel) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => _cancel(o),
            icon: const Icon(Icons.cancel_outlined),
            label: const Text('Hủy đơn hàng'),
          ),
        ],
        if (o.status == 'Shipping')
          _hint('Đơn đang được giao nên không thể hủy. Sau khi nhận hàng, nếu có vấn đề bạn có thể yêu cầu trả hàng trong 7 ngày.'),
        if (o.canRequestReturn)
          OutlinedButton.icon(
            onPressed: () => _requestReturn(o),
            icon: const Icon(Icons.assignment_return_outlined),
            label: Text('Yêu cầu trả hàng / hoàn tiền (hạn đến ${Fmt.date(o.returnDeadline!)})'),
          ),
        if (o.returnStatus == 'Requested') _hint('Shop đang xem xét yêu cầu trả hàng của bạn.'),
        if (o.refundStatus == 'Pending')
          _hint('Shop sẽ chuyển trả ${Fmt.money(o.refundAmount ?? o.totalAmount)} cho bạn trong thời gian sớm nhất.'),
      ],
    );
  }
}
