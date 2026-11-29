import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:signalr_netcore/signalr_client.dart';

import '../config/api_config.dart';

/// Một tin realtime từ server.
/// - type "order": đơn hàng [orderId] vừa thay đổi (tạo mới, đổi trạng thái, hủy, trả hàng, hoàn tiền...)
/// - type "group": nhóm [groupId] vừa thay đổi (nạp quỹ, sửa ngân sách, thành viên vào / ra,
///   "added": mình vừa được bạn bè thêm vào nhóm [name])
/// - type "friend": lời mời kết bạn / đồng ý / hủy kết bạn ([fromUserId] -> [toUserId], [name] là tên người làm)
class RealtimeEvent {
  final String type;
  final String action;
  final int? orderId;
  final String? orderCode;
  final int? userId;
  final int? groupId;
  final String? status;
  final int? fromUserId;
  final int? toUserId;
  final String? name;
  final String? byName;
  /// Thông báo: mở gì khi bấm "Xem" (VD "debts:3", "order:12").
  final String? link;

  const RealtimeEvent({
    required this.type,
    required this.action,
    this.orderId,
    this.orderCode,
    this.userId,
    this.groupId,
    this.status,
    this.fromUserId,
    this.toUserId,
    this.name,
    this.byName,
    this.link,
  });

  bool get isOrder => type == 'order';
  bool get isGroup => type == 'group';
  bool get isFriend => type == 'friend';
  /// Có thông báo mới cho chuông (tiêu đề ở [name]).
  bool get isNotification => type == 'notification';
  /// Admin vừa thêm / sửa / xóa danh mục, sản phẩm.
  bool get isCatalog => type == 'catalog';

  /// Tin này có làm thay đổi dữ liệu của nhóm [id] không (đơn của nhóm hoặc chính nhóm).
  bool touchesGroup(int id) => groupId == id;
}

/// Kết nối SignalR tới backend (/hubs/app). Server chỉ báo "có thay đổi",
/// màn hình nào đang mở dữ liệu liên quan thì tự gọi lại API để lấy dữ liệu mới.
///
/// Mở kết nối khi đăng nhập ([connect]), đóng khi đăng xuất ([disconnect]).
/// Mất mạng thì tự kết nối lại.
class RealtimeService {
  RealtimeService._();
  static final instance = RealtimeService._();

  final _events = StreamController<RealtimeEvent>.broadcast();
  Stream<RealtimeEvent> get events => _events.stream;

  /// true khi đang kết nối được với server (hiển thị chấm xanh "Trực tuyến" nếu cần).
  final connected = ValueNotifier<bool>(false);

  HubConnection? _conn;
  String? _token;
  Timer? _retry;

  String get _hubUrl => '${ApiConfig.baseUrl}/hubs/app';

  Future<void> connect(String token) async {
    if (_token == token && _conn != null) return;
    await disconnect();
    _token = token;
    final conn = HubConnectionBuilder()
        .withUrl(_hubUrl, options: HttpConnectionOptions(accessTokenFactory: () async => token))
        .withAutomaticReconnect(retryDelays: [0, 2000, 5000, 10000, 20000])
        .build();

    conn.on('orderChanged', (args) => _emit('order', args));
    conn.on('groupChanged', (args) => _emit('group', args));
    conn.on('friendChanged', (args) => _emit('friend', args));
    conn.on('notification', (args) => _emit('notification', args));
    conn.on('catalogChanged', (args) => _emit('catalog', args));
    conn.onreconnecting(({error}) => connected.value = false);
    conn.onreconnected(({connectionId}) => connected.value = true);
    // Hết số lần tự kết nối lại (server tắt lâu): 15 giây thử lại một lần
    conn.onclose(({error}) {
      connected.value = false;
      if (identical(_conn, conn)) _scheduleRetry();
    });
    _conn = conn;
    await _start(conn);
  }

  Future<void> _start(HubConnection conn) async {
    try {
      await conn.start();
      connected.value = true;
    } catch (e) {
      debugPrint('Realtime: chưa kết nối được ($e)');
      connected.value = false;
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 15), () {
      final conn = _conn;
      if (conn != null && _token != null && conn.state == HubConnectionState.Disconnected) _start(conn);
    });
  }

  Future<void> disconnect() async {
    _retry?.cancel();
    final conn = _conn;
    _conn = null;
    _token = null;
    connected.value = false;
    if (conn != null) {
      try {
        await conn.stop();
      } catch (_) {}
    }
  }

  /// Gọi khi mở trang nhóm: chắc chắn nhận tin của nhóm (kể cả nhóm vừa tham gia sau lúc kết nối).
  Future<void> watchGroup(int groupId) async {
    final conn = _conn;
    if (conn == null || conn.state != HubConnectionState.Connected) return;
    try {
      await conn.invoke('WatchGroup', args: [groupId]);
    } catch (_) {}
  }

  void _emit(String type, List<Object?>? args) {
    final m = (args != null && args.isNotEmpty && args.first is Map) ? Map<String, dynamic>.from(args.first as Map) : <String, dynamic>{};
    _events.add(RealtimeEvent(
      type: type,
      action: (m['action'] ?? m['type']) as String? ?? '', // thông báo: action = loại (budget, expense...)
      orderId: m['orderId'] as int?,
      orderCode: m['code'] as String?,
      userId: m['userId'] as int?,
      groupId: m['groupId'] as int?,
      status: m['status'] as String?,
      fromUserId: m['fromUserId'] as int?,
      toUserId: m['toUserId'] as int?,
      name: (m['fromName'] ?? m['groupName'] ?? m['title']) as String?,
      byName: m['byName'] as String?,
      link: m['link'] as String?,
    ));
  }
}
