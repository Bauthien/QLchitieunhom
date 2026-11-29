import '../../core/network/api_client.dart';
import '../models/models.dart';

/// [MEMBER] Bạn bè: /api/friends
class FriendService {
  final _api = ApiClient.instance;

  Future<FriendLists> lists() async => FriendLists.fromJson(await _api.get('/friends'));

  /// Tìm theo email, số điện thoại (đúng) hoặc tên (có chứa).
  Future<List<UserSearchResult>> search(String q) async =>
      (await _api.get('/friends/search', query: {'q': q}) as List).map((e) => UserSearchResult.fromJson(e)).toList();

  /// Trả về câu thông báo của server.
  Future<String> sendRequest(int userId) async => (await _api.post('/friends/requests', {'userId': userId}))['message'];
  Future<void> accept(int friendshipId) => _api.post('/friends/requests/$friendshipId/accept');
  /// Từ chối lời mời đã nhận / thu hồi lời mời đã gửi.
  Future<void> deleteRequest(int friendshipId) => _api.delete('/friends/requests/$friendshipId');
  Future<void> unfriend(int userId) => _api.delete('/friends/$userId');
}
