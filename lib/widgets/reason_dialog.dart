import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Hộp thoại chọn lý do (hủy đơn, từ chối trả hàng...).
/// Chọn một lý do có sẵn, chọn "Lý do khác" thì nhập tay. Trả về null nếu bấm Đóng.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  String? message,
  required List<String> presets,
  String confirmText = 'Xác nhận',
  bool danger = true,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(
          title: title, message: message, presets: presets, confirmText: confirmText, danger: danger),
    );

const _other = 'Lý do khác';

class _ReasonDialog extends StatefulWidget {
  final String title;
  final String? message;
  final List<String> presets;
  final String confirmText;
  final bool danger;
  const _ReasonDialog({required this.title, this.message, required this.presets, required this.confirmText, required this.danger});

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _text = TextEditingController();
  String? _choice;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _choice == _other ? _text.text.trim() : _choice;
    if (reason == null || reason.isEmpty) {
      setState(() => _error = _choice == null ? 'Vui lòng chọn lý do' : 'Vui lòng nhập lý do');
      return;
    }
    Navigator.pop(context, reason);
  }

  @override
  Widget build(BuildContext context) {
    final options = [...widget.presets, _other];
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (widget.message != null) ...[
              Text(widget.message!, style: const TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 8),
            ],
            RadioGroup<String>(
              groupValue: _choice,
              onChanged: (v) => setState(() {
                _choice = v;
                _error = null;
              }),
              child: Column(children: [
                for (final o in options)
                  RadioListTile<String>(
                    value: o,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(o),
                  ),
              ]),
            ),
            if (_choice == _other)
              TextField(
                controller: _text,
                autofocus: true,
                maxLines: 2,
                maxLength: 300,
                decoration: const InputDecoration(hintText: 'Nhập lý do...'),
              ),
            if (_error != null) Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng')),
        FilledButton(
          style: widget.danger ? FilledButton.styleFrom(backgroundColor: AppColors.danger) : null,
          onPressed: _submit,
          child: Text(widget.confirmText),
        ),
      ],
    );
  }
}
