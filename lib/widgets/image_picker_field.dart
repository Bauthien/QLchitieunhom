import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/theme/app_colors.dart';
import 'app_image.dart';

/// Ô chọn ảnh (dùng cho form thêm/sửa danh mục, sản phẩm).
/// Hiển thị ảnh mới chọn, hoặc ảnh hiện tại trên server.
class ImagePickerField extends StatefulWidget {
  final String? currentUrl;
  final ValueChanged<XFile?> onPicked;

  /// Gọi khi người dùng bấm "Xóa ảnh" (chỉ hiện nếu cho phép).
  final VoidCallback? onRemoveCurrent;
  final double height;

  const ImagePickerField({super.key, this.currentUrl, required this.onPicked, this.onRemoveCurrent, this.height = 200});

  @override
  State<ImagePickerField> createState() => _ImagePickerFieldState();
}

class _ImagePickerFieldState extends State<ImagePickerField> {
  Uint8List? _bytes;
  bool _removed = false;

  Future<void> _pick() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200, imageQuality: 85);
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _bytes = bytes;
      _removed = false;
    });
    widget.onPicked(file);
  }

  void _clear() {
    setState(() {
      if (_bytes != null) {
        _bytes = null;
        widget.onPicked(null);
      } else {
        _removed = true;
        widget.onRemoveCurrent?.call();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasCurrent = widget.currentUrl != null && !_removed;
    final hasImage = _bytes != null || hasCurrent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _pick,
          child: Container(
            height: widget.height,
            decoration: BoxDecoration(
              color: AppColors.primarySoft.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primaryLight, width: 1.4),
            ),
            clipBehavior: Clip.antiAlias,
            child: _bytes != null
                ? Image.memory(_bytes!, fit: BoxFit.cover)
                : hasCurrent
                ? AppImage(url: widget.currentUrl)
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate_outlined, size: 44, color: AppColors.primary),
                      SizedBox(height: 8),
                      Text(
                        'Bấm để chọn ảnh',
                        style: TextStyle(color: AppColors.primaryDark, fontWeight: FontWeight.w600),
                      ),
                      Text('JPG, PNG, WEBP · tối đa 5MB', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    ],
                  ),
          ),
        ),
        if (hasImage)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(onPressed: _pick, icon: const Icon(Icons.swap_horiz_rounded), label: const Text('Đổi ảnh')),
              if (_bytes != null || widget.onRemoveCurrent != null)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                  onPressed: _clear,
                  icon: Icon(_bytes != null && hasCurrent ? Icons.undo_rounded : Icons.delete_outline_rounded),
                  label: Text(_bytes != null ? (hasCurrent ? 'Bỏ ảnh mới, giữ ảnh cũ' : 'Bỏ ảnh mới') : 'Xóa ảnh'),
                ),
            ],
          ),
      ],
    );
  }
}
