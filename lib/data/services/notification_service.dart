import '../../core/network/api_client.dart';
import '../models/models.dart';

/// [DÙNG CHUNG] Chuông thông báo: /api/notifications
class NotificationApi {
  final _api = ApiClient.instance;

  /// [link] để lọc, VD "group:3" lấy thông báo của một nhóm.
  Future<Paged<AppNotification>> list({int page = 1, String? link, int pageSize = 15}) async =>
      Paged.fromJson(await _api.get('/notifications', query: {'page': page, 'pageSize': pageSize, 'link': link}), AppNotification.fromJson);
  Future<int> unreadCount() async => (await _api.get('/notifications/unread-count'))['count'] as int;
  Future<void> markRead(int id) => _api.post('/notifications/$id/read');
  Future<void> markAllRead() => _api.post('/notifications/read-all');
}
