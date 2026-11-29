import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/models.dart';
import '../../../data/services/order_service.dart';
import '../../../widgets/common.dart';

/// [CHỨC NĂNG] Yêu cầu trả hàng / hoàn tiền sau khi đã nhận hàng.
/// Chọn lý do, mô tả thêm, chụp 1-3 ảnh sản phẩm làm minh chứng. Shop duyệt thì được hoàn tiền.
class ReturnRequestScreen extends StatefulWidget {
  final Order order;
  const ReturnRequestScreen({super.key, required this.order});

  @override
  State<ReturnRequestScreen> createState() => _ReturnRequestScreenState();
}

class _ReturnRequestScreenState extends State<ReturnRequestScreen> {
  static const _reasons = [
    'Sản phẩm bị lỗi, hư hỏng',
    'Giao sai sản phẩm',
    'Giao thiếu hàng',
    'Sản phẩm hết hạn sử dụng',
    'Sản phẩm khác với mô tả',
  ];
  static const _maxImages = 3;

  final _detail = TextEditingController();
  final _images = <(XFile, Uint8List)>[];
  String? _reason;
  bool _sending = false;

  @override
  void dispose() {
    _detail.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final files = await ImagePicker().pickMultiImage(maxWidth: 1400, imageQuality: 85, limit: _maxImages - _images.length);
    for (final f in files.take(_maxImages - _images.length)) {
      final bytes = await f.readAsBytes();
      setState(() => _images.add((f, bytes)));
    }
  }

  Future<void> _submit() async {
    if (_reason == null) return showSnack(context, 'Vui lòng chọn lý do trả hàng', error: true);
    if (_images.isEmpty) return showSnack(context, 'Vui lòng thêm ít nhất 1 ảnh sản phẩm', error: true);
    final detail = _detail.text.trim();
    final reason = detail.isEmpty ? _reason! : '$_reason. $detail';
    setState(() => _sending = true);
    try {
      await OrderService().requestReturn(widget.order.id, reason, _images.map((e) => e.$1).toList());
      if (!mounted) return;
      showSnack(context, 'Đã gửi yêu cầu trả hàng, vui lòng chờ shop duyệt');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Scaffold(
      appBar: AppBar(actions: const [HomeButton()], title: const Text('Yêu cầu trả hàng')),
      body: ResponsiveCenter(
        maxWidth: 760,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.receipt_long_rounded, color: AppColors.primary),
                title: Text('Đơn ${o.code}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '${o.itemCount} sản phẩm · ${Fmt.money(o.totalAmount)}'
                  '${o.returnDeadline != null ? '\nHạn trả hàng: ${Fmt.dateTime(o.returnDeadline!)}' : ''}',
                ),
                isThreeLine: o.returnDeadline != null,
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lý do trả hàng',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final r in _reasons) FilterPill(label: r, selected: _reason == r, onTap: () => setState(() => _reason = r)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _detail,
                      maxLines: 3,
                      maxLength: 300,
                      decoration: const InputDecoration(labelText: 'Mô tả thêm (không bắt buộc)', alignLabelWithHint: true),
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ảnh sản phẩm (${_images.length}/$_maxImages)',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.navy),
                    ),
                    Text(
                      'Chụp rõ chỗ lỗi, tem nhãn hoặc sản phẩm bị giao sai',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (var i = 0; i < _images.length; i++)
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.memory(_images[i].$2, width: 96, height: 96, fit: BoxFit.cover),
                              ),
                              Positioned(
                                right: 2,
                                top: 2,
                                child: InkWell(
                                  onTap: () => setState(() => _images.removeAt(i)),
                                  child: const CircleAvatar(
                                    radius: 12,
                                    backgroundColor: Colors.black54,
                                    child: Icon(Icons.close, size: 14, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        if (_images.length < _maxImages)
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: _pick,
                            child: Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.primary, width: 1.4),
                                color: AppColors.primarySoft,
                              ),
                              child: const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.add_a_photo_outlined, color: AppColors.primaryDark),
                                  SizedBox(height: 4),
                                  Text('Thêm ảnh', style: TextStyle(fontSize: 12, color: AppColors.primaryDark)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: AppColors.primarySoft,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  o.paymentMethod == 'FUND'
                      ? 'Shop duyệt yêu cầu thì ${Fmt.money(o.totalAmount)} được hoàn ngay vào quỹ nhóm.'
                      : 'Shop duyệt yêu cầu thì sẽ chuyển trả ${Fmt.money(o.totalAmount)} cho bạn và xác nhận đã hoàn tiền trên app.',
                  style: const TextStyle(color: AppColors.primaryDark),
                ),
              ),
            ),
            const SizedBox(height: 16),
            PrimaryButton(label: 'Gửi yêu cầu', icon: Icons.send_rounded, loading: _sending, onPressed: _submit),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
