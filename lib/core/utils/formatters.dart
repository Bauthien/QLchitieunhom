import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_colors.dart';

class Fmt {
  static final _money = NumberFormat.decimalPattern('vi_VN');
  static final _date = DateFormat('dd/MM/yyyy');
  static final _dateTime = DateFormat('HH:mm - dd/MM/yyyy');

  /// 185000 -> "185.000 ₫"
  static String money(num value) => '${_money.format(value)} ₫';

  /// 1500000 -> "1,5tr" (dùng cho biểu đồ)
  static String compact(num v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(v % 1000000 == 0 ? 0 : 1)}tr';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}k';
    return v.toStringAsFixed(0);
  }

  static String date(DateTime d) => _date.format(d);
  static String dateTime(DateTime d) => _dateTime.format(d);
}

/// Nhãn + màu cho trạng thái đơn hàng.
class OrderStatusInfo {
  final String label;
  final Color color;
  final IconData icon;
  const OrderStatusInfo(this.label, this.color, this.icon);

  static const order = ['Pending', 'Confirmed', 'Shipping', 'Completed'];

  static OrderStatusInfo of(String status) {
    switch (status) {
      case 'Pending':
        return const OrderStatusInfo('Chờ xác nhận', AppColors.warning, Icons.hourglass_top_rounded);
      case 'Confirmed':
        return const OrderStatusInfo('Đã xác nhận', AppColors.primary, Icons.task_alt_rounded);
      case 'Shipping':
        return const OrderStatusInfo('Đang giao', AppColors.purple, Icons.local_shipping_rounded);
      case 'Completed':
        return const OrderStatusInfo('Hoàn thành', AppColors.success, Icons.verified_rounded);
      case 'Cancelled':
        return const OrderStatusInfo('Đã hủy', AppColors.danger, Icons.cancel_rounded);
      case 'Returned':
        return const OrderStatusInfo('Đã trả hàng', AppColors.textSecondary, Icons.assignment_return_rounded);
    }
    return OrderStatusInfo(status, AppColors.textSecondary, Icons.help_outline);
  }
}

/// Nhãn phương thức thanh toán.
class PaymentMethodInfo {
  final String code;
  final String label;
  final String desc;
  final IconData icon;
  const PaymentMethodInfo(this.code, this.label, this.desc, this.icon);

  static const all = [
    PaymentMethodInfo('COD', 'Thanh toán khi nhận hàng', 'Trả tiền mặt khi nhận hàng', Icons.payments_rounded),
    PaymentMethodInfo('VIETQR', 'Chuyển khoản VietQR', 'Quét mã QR bằng app ngân hàng', Icons.qr_code_2_rounded),
    PaymentMethodInfo('VNPAY', 'Ví VNPay', 'Thanh toán qua cổng VNPay (sandbox)', Icons.account_balance_wallet_rounded),
    PaymentMethodInfo('FUND', 'Quỹ nhóm', 'Trừ tiền từ quỹ chung của nhóm', Icons.savings_rounded),
  ];

  static PaymentMethodInfo of(String code) => all.firstWhere((m) => m.code == code, orElse: () => all.first);
}

/// Nhãn trạng thái trả hàng / hoàn tiền.
class AfterSaleInfo {
  static (String, Color) returnStatus(String s) => switch (s) {
        'Requested' => ('Chờ shop duyệt', AppColors.warning),
        'Approved' => ('Đã chấp nhận trả hàng', AppColors.success),
        'Rejected' => ('Bị từ chối', AppColors.danger),
        _ => (s, AppColors.textSecondary),
      };

  static (String, Color) refundStatus(String s) => switch (s) {
        'Pending' => ('Đang chờ hoàn tiền', AppColors.warning),
        'Refunded' => ('Đã hoàn tiền', AppColors.success),
        _ => (s, AppColors.textSecondary),
      };
}
