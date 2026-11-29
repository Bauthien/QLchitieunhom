import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/services/order_service.dart';
import '../../../widgets/common.dart';
import '../../shared/order_detail_screen.dart';

/// [CHỨC NĂNG - điểm cộng] Thanh toán online VietQR / VNPay.
/// Mã QR do backend tự tạo. Có nút "Giả lập thanh toán thành công" để demo.
class PaymentScreen extends StatefulWidget {
  final Order order;

  /// true: sau khi thanh toán xong thì thay màn hình này bằng chi tiết đơn.
  final bool openDetailAfter;
  const PaymentScreen({super.key, required this.order, this.openDetailAfter = false});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  final _service = OrderService();
  late Future<PaymentInfo> _future;
  bool _paying = false;
  int _secondsLeft = 15 * 60;
  Timer? _timer;

  bool get _isVnPay => widget.order.paymentMethod == 'VNPAY';
  Color get _brand => _isVnPay ? const Color(0xFF005BAA) : AppColors.primaryDark;

  @override
  void initState() {
    super.initState();
    _future = _service.paymentInfo(widget.order.id);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_secondsLeft > 0 && mounted) setState(() => _secondsLeft--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _simulate() async {
    setState(() => _paying = true);
    try {
      await _service.simulatePayment(widget.order.id);
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 64),
          title: const Text('Thanh toán thành công', textAlign: TextAlign.center),
          content: Text(
            'Đơn hàng ${widget.order.code} đã được thanh toán ${Fmt.money(widget.order.totalAmount)}.',
            textAlign: TextAlign.center,
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Xem đơn hàng'))],
        ),
      );
      if (!mounted) return;
      _done();
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  void _done() {
    if (widget.openDetailAfter) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: widget.order.id)));
    } else {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mm = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final ss = (_secondsLeft % 60).toString().padLeft(2, '0');
    return Scaffold(
      appBar: AppBar(
        actions: const [HomeButton()],
        backgroundColor: _brand,
        foregroundColor: Colors.white,
        title: Text(_isVnPay ? 'Cổng VNPay (Sandbox)' : 'Thanh toán VietQR', style: const TextStyle(color: Colors.white)),
      ),
      body: FutureBuilder<PaymentInfo>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorView(error: snap.error!, onRetry: () => setState(() => _future = _service.paymentInfo(widget.order.id)));
          }
          if (!snap.hasData) return const LoadingView();
          final info = snap.data!;
          return ResponsiveCenter(
            maxWidth: 520,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Text(
                          info.provider,
                          style: TextStyle(color: _brand, fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Quét mã bằng ứng dụng ${_isVnPay ? 'VNPay / ngân hàng' : 'ngân hàng'}',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            border: Border.all(color: _brand.withValues(alpha: 0.4), width: 2),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: QrImageView(
                            data: info.qrData,
                            size: 230,
                            backgroundColor: Colors.white,
                            eyeStyle: QrEyeStyle(eyeShape: QrEyeShape.square, color: _brand),
                            dataModuleStyle: QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: AppColors.textPrimary),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Pill(text: 'Mã hết hạn sau $mm:$ss', color: AppColors.warning, icon: Icons.timer_outlined),
                        const SizedBox(height: 18),
                        Text(
                          Fmt.money(info.amount),
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.accent),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        if (info.bankName != null) _row('Ngân hàng', info.bankName!),
                        if (info.accountNo != null) _row('Số tài khoản', info.accountNo!, copy: true),
                        if (info.accountName != null) _row('Chủ tài khoản', info.accountName!),
                        _row('Mã đơn hàng', widget.order.code),
                        _row('Nội dung CK', info.content, copy: true),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                PrimaryButton(
                  label: 'Giả lập thanh toán thành công',
                  icon: Icons.verified_rounded,
                  color: AppColors.success,
                  loading: _paying,
                  onPressed: _simulate,
                ),
                const SizedBox(height: 10),
                OutlinedButton(onPressed: _done, child: const Text('Thanh toán sau')),
                const SizedBox(height: 12),
                Text(
                  'Lưu ý: Đây là môi trường demo. Nút "Giả lập" thay cho bước ngân hàng/VNPay gửi kết quả về hệ thống.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textHint, fontSize: 12),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _row(String label, String value, {bool copy = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        SizedBox(
          width: 120,
          child: Text(label, style: TextStyle(color: AppColors.textSecondary)),
        ),
        Expanded(
          child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        if (copy)
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Sao chép',
            icon: const Icon(Icons.copy_rounded, size: 18),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: value));
              showSnack(context, 'Đã sao chép');
            },
          ),
      ],
    ),
  );
}
