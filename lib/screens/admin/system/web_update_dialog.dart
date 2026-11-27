import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/web/page_reload.dart';
import '../../../data/services/admin_service.dart';
import '../../../widgets/common.dart';

/// [ADMIN] Cập nhật bản web đang chia sẻ: server dựng lại app từ code mới rồi trang tự tải lại.
Future<void> showWebUpdateDialog(BuildContext context) =>
    showDialog(context: context, barrierDismissible: false, builder: (_) => const _WebUpdateDialog());

class _WebUpdateDialog extends StatefulWidget {
  const _WebUpdateDialog();

  @override
  State<_WebUpdateDialog> createState() => _WebUpdateDialogState();
}

class _WebUpdateDialogState extends State<_WebUpdateDialog> {
  final _service = AdminService();
  Map<String, dynamic>? _status;
  String? _error;
  String _mode = 'web';
  bool _waitingRestart = false;
  bool _showLog = false;
  Timer? _timer;

  bool get _running => _status?['running'] == true || _waitingRestart;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final s = await _service.updateStatus();
      if (!mounted) return;
      final wasRunning = _status?['running'] == true;
      setState(() {
        _status = s;
        _error = null;
      });
      if (_waitingRestart) {
        // Server đã chạy lại sau khi khởi động lại
        reloadPage();
        return;
      }
      if (s['running'] == true) {
        _poll();
      } else if (wasRunning && s['success'] == true) {
        if (_mode == 'backend') {
          setState(() => _waitingRestart = true);
          _poll(seconds: 3);
        } else {
          reloadPage();
        }
      }
    } catch (e) {
      if (!mounted) return;
      if (_waitingRestart) {
        _poll(seconds: 3); // server đang tắt để chạy lại, thử tiếp
      } else {
        setState(() => _error = e is Exception ? e.toString().replaceFirst('Exception: ', '') : '$e');
      }
    }
  }

  void _poll({int seconds = 2}) {
    _timer?.cancel();
    _timer = Timer(Duration(seconds: seconds), _refresh);
  }

  Future<void> _start() async {
    final ok = await confirmDialog(
      context,
      title: 'Cập nhật app?',
      message: _mode == 'web'
          ? 'Server sẽ dựng lại bản web từ code hiện tại, mất khoảng 1–2 phút. Người đang dùng cần tải lại trang để thấy bản mới.'
          : 'Server sẽ dựng lại cả backend và bản web rồi tự khởi động lại. Link sẽ ngắt khoảng 1 phút.',
      confirmText: 'Cập nhật',
    );
    if (!ok || !mounted) return;
    try {
      await _service.startUpdate(_mode);
      await _refresh();
    } catch (e) {
      if (mounted) showSnack(context, '$e'.replaceFirst('Exception: ', ''), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    final canRestart = s?['canRestart'] == true;
    final success = s?['success'];
    final log = (s?['log'] as String?) ?? '';
    return AlertDialog(
      title: const Row(children: [
        Icon(Icons.system_update_alt_rounded, color: AppColors.primary),
        SizedBox(width: 10),
        Text('Cập nhật app'),
      ]),
      content: SizedBox(
        width: 460,
        child: s == null && _error == null
            ? const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  if (_error != null) Text(_error!, style: const TextStyle(color: AppColors.danger)),
                  if (s != null) ...[
                    Text('Bản web hiện tại dựng lúc: ${s['webVersion'] ?? 'chưa có'}'),
                    const SizedBox(height: 12),
                    if (_running) ...[
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                      Text(_waitingRestart ? 'Đang chờ server khởi động lại...' : '${s['step']}...'),
                    ] else ...[
                      RadioGroup<String>(
                        groupValue: _mode,
                        onChanged: (v) => setState(() => _mode = v!),
                        child: Column(children: [
                          const RadioListTile(
                            value: 'web',
                            contentPadding: EdgeInsets.zero,
                            title: Text('Chỉ sửa app (thư mục lib)'),
                            subtitle: Text('Dựng lại bản web, không ngắt link'),
                          ),
                          RadioListTile(
                            value: 'backend',
                            enabled: canRestart,
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Có sửa backend (thư mục backend)'),
                            subtitle: Text(canRestart
                                ? 'Dựng lại server và bản web, link ngắt khoảng 1 phút'
                                : 'Chỉ dùng được khi server chạy bằng chia_se_web.bat'),
                          ),
                        ]),
                      ),
                      if (success != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'Lần trước: ${s['message']}',
                            style: TextStyle(color: success == true ? AppColors.success : AppColors.danger),
                          ),
                        ),
                    ],
                    if (log.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() => _showLog = !_showLog),
                        child: Text(_showLog ? 'Ẩn nhật ký' : 'Xem nhật ký'),
                      ),
                    if (_showLog)
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxHeight: 220),
                        padding: const EdgeInsets.all(8),
                        color: const Color(0xFF1E1E1E),
                        child: SingleChildScrollView(
                          reverse: true,
                          child: SelectableText(log,
                              style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Colors.white70)),
                        ),
                      ),
                  ],
                ]),
              ),
      ),
      actions: [
        TextButton(onPressed: _running ? null : () => Navigator.pop(context), child: const Text('Đóng')),
        FilledButton.icon(
          onPressed: s == null || _running ? null : _start,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Cập nhật'),
        ),
      ],
    );
  }
}
