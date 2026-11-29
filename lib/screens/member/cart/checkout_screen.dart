import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/models.dart';
import '../../../data/services/group_service.dart';
import '../../../data/services/order_service.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/cart_provider.dart';
import '../../../widgets/app_image.dart';
import '../../../widgets/common.dart';
import '../../shared/order_detail_screen.dart';
import 'payment_screen.dart';

/// [CHỨC NĂNG] Đặt hàng (checkout): thông tin nhận hàng, chọn nhóm chi tiêu, phương thức thanh toán.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _note = TextEditingController();
  final _orders = OrderService();
  late Future<List<GroupSummary>> _groups;
  List<GroupSummary> _groupList = [];
  String _method = 'COD';
  int? _groupId;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    final u = context.read<AuthProvider>().user!;
    _name.text = u.fullName;
    _phone.text = u.phone ?? '';
    _address.text = u.address ?? '';
    _groups = GroupService().myGroups();
    _groups
        .then((g) {
          if (mounted) setState(() => _groupList = g);
        })
        .catchError((_) {});
  }

  GroupSummary? get _group => _groupList.where((g) => g.id == _groupId).firstOrNull;

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _placeOrder() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final order = await _orders.checkout(
        receiverName: _name.text.trim(),
        phone: _phone.text.trim(),
        address: _address.text.trim(),
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        paymentMethod: _method,
        groupId: _groupId,
      );
      if (!mounted) return;
      context.read<CartProvider>().markEmpty();
      // Server có thể vừa lưu số điện thoại / địa chỉ vào hồ sơ (lần đặt đầu tiên): tải lại hồ sơ
      context.read<AuthProvider>().refreshMe().catchError((_) {});
      final nav = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      // Đóng checkout + giỏ hàng (nếu mở dạng trang riêng), rồi mở trang tiếp theo
      nav.popUntil((r) => r.isFirst);
      if (!order.canPayOnline) {
        // COD, hoặc đã trả bằng quỹ nhóm
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              order.paymentMethod == 'FUND'
                  ? 'Đặt hàng thành công! Đã trừ ${Fmt.money(order.totalAmount)} từ quỹ nhóm'
                  : 'Đặt hàng thành công! Mã đơn: ${order.code}',
            ),
          ),
        );
        nav.push(MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: order.id)));
      } else {
        nav.push(MaterialPageRoute(builder: (_) => PaymentScreen(order: order, openDetailAfter: true)));
      }
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>().cart;
    return Scaffold(
      appBar: AppBar(title: const Text('Đặt hàng')),
      body: Form(
        key: _form,
        child: ResponsiveCenter(
          maxWidth: 860,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _section(
                'Thông tin nhận hàng',
                Icons.local_shipping_outlined,
                Column(
                  children: [
                    TextFormField(
                      controller: _name,
                      validator: (v) => Validators.required(v, 'tên người nhận'),
                      decoration: const InputDecoration(labelText: 'Người nhận', prefixIcon: Icon(Icons.person_outline)),
                    ),
                    const SizedBox(height: 12),
                    // Số điện thoại lấy theo hồ sơ, không sửa ở đây (muốn đổi thì vào Tài khoản > Chỉnh sửa thông tin).
                    // Hồ sơ chưa có số thì cho nhập, server sẽ lưu số này vào hồ sơ.
                    Builder(
                      builder: (context) {
                        final hasPhone = (context.read<AuthProvider>().user?.phone ?? '').isNotEmpty;
                        return TextFormField(
                          controller: _phone,
                          readOnly: hasPhone,
                          keyboardType: TextInputType.phone,
                          validator: Validators.phone,
                          decoration: InputDecoration(
                            labelText: 'Số điện thoại',
                            prefixIcon: const Icon(Icons.phone_outlined),
                            suffixIcon: hasPhone ? const Icon(Icons.lock_outline_rounded, size: 18) : null,
                            helperText: hasPhone
                                ? 'Theo hồ sơ của bạn. Đổi số trong Tài khoản > Chỉnh sửa thông tin'
                                : 'Số này sẽ được lưu vào hồ sơ của bạn',
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _address,
                      maxLines: 2,
                      validator: (v) => Validators.required(v, 'địa chỉ'),
                      decoration: const InputDecoration(
                        labelText: 'Địa chỉ nhận hàng',
                        prefixIcon: Icon(Icons.location_on_outlined),
                        helperText: 'Lấy từ hồ sơ, có thể sửa cho đơn này',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _note,
                      decoration: const InputDecoration(
                        labelText: 'Ghi chú (không bắt buộc)',
                        prefixIcon: Icon(Icons.sticky_note_2_outlined),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _section(
                'Tính vào chi tiêu nhóm',
                Icons.groups_outlined,
                FutureBuilder<List<GroupSummary>>(
                  future: _groups,
                  builder: (context, snap) {
                    final groups = snap.data ?? [];
                    return DropdownButtonFormField<int?>(
                      initialValue: _groupId,
                      isExpanded: true,
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.account_balance_wallet_outlined)),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Chi tiêu cá nhân (không thuộc nhóm)')),
                        for (final g in groups)
                          DropdownMenuItem(
                            value: g.id,
                            child: Text(g.name, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) => setState(() {
                        _groupId = v;
                        if (_method == 'FUND' && v == null) _method = 'COD'; // bỏ chọn nhóm thì không trả bằng quỹ được
                      }),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              _section(
                'Phương thức thanh toán',
                Icons.payments_outlined,
                Column(
                  children: [
                    for (final m in PaymentMethodInfo.all)
                      if (m.code != 'FUND')
                        _PaymentOption(info: m, selected: _method == m.code, onTap: () => setState(() => _method = m.code))
                      else
                        // Quỹ nhóm: phải chọn nhóm, và quỹ phải đủ tiền
                        Builder(
                          builder: (context) {
                            final g = _group;
                            final enough = g != null && g.fundBalance >= cart.totalAmount;
                            final desc = g == null
                                ? 'Chọn nhóm ở mục trên để trả bằng quỹ chung'
                                : enough
                                ? 'Quỹ "${g.name}" còn ${Fmt.money(g.fundBalance)}'
                                : 'Quỹ "${g.name}" chỉ còn ${Fmt.money(g.fundBalance)}, không đủ. Hãy nạp thêm trong trang nhóm';
                            if (_method == 'FUND' && !enough) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) setState(() => _method = 'COD');
                              });
                            }
                            return _PaymentOption(
                              info: m,
                              desc: desc,
                              enabled: enough,
                              selected: _method == m.code,
                              onTap: () => setState(() => _method = m.code),
                            );
                          },
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _section(
                'Đơn hàng (${cart.totalQuantity} sản phẩm)',
                Icons.receipt_long_outlined,
                Column(
                  children: [
                    for (final i in cart.items)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            AppImage(
                              url: i.imageUrl,
                              seed: i.productName,
                              icon: productIcon(i.productName),
                              width: 44,
                              height: 44,
                              radius: BorderRadius.circular(8),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text('${i.productName} × ${i.quantity}', maxLines: 2, overflow: TextOverflow.ellipsis)),
                            Text(Fmt.money(i.lineTotal), style: const TextStyle(fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    const Divider(height: 24),
                    _line('Tạm tính', Fmt.money(cart.totalAmount)),
                    _line('Phí giao hàng', 'Miễn phí'),
                  ],
                ),
              ),
              const SizedBox(height: 90),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, -4))],
        ),
        child: SafeArea(
          child: ResponsiveCenter(
            maxWidth: 860,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Tổng thanh toán', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                        Text(
                          Fmt.money(cart.totalAmount),
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.accent),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 180,
                    child: PrimaryButton(
                      label: 'Xác nhận đặt',
                      icon: Icons.check_circle_rounded,
                      color: AppColors.accent,
                      loading: _loading,
                      onPressed: cart.items.isEmpty ? null : _placeOrder,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String title, IconData icon, Widget child) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    ),
  );

  Widget _line(String a, String b) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(a, style: const TextStyle(color: AppColors.textSecondary)),
        ),
        Text(b, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

class _PaymentOption extends StatelessWidget {
  final PaymentMethodInfo info;
  final bool selected;
  final VoidCallback onTap;
  final String? desc;
  final bool enabled;
  const _PaymentOption({required this.info, required this.selected, required this.onTap, this.desc, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onTap : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: selected ? AppColors.primarySoft : AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.6 : 1),
            ),
            child: Row(
              children: [
                Icon(info.icon, color: selected ? AppColors.primaryDark : AppColors.textSecondary, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(info.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(desc ?? info.desc, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    ],
                  ),
                ),
                Icon(
                  selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: selected ? AppColors.primary : AppColors.textHint,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
