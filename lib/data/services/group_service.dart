import '../../core/network/api_client.dart';
import '../models/models.dart';

/// [MEMBER] Nhóm chi tiêu: /api/groups
class GroupService {
  final _api = ApiClient.instance;

  Future<List<GroupSummary>> myGroups() async =>
      (await _api.get('/groups') as List).map((e) => GroupSummary.fromJson(e)).toList();

  Future<void> create({required String name, String? description, required num monthlyBudget}) =>
      _api.post('/groups', {'name': name, 'description': description, 'monthlyBudget': monthlyBudget});

  Future<String> join(String inviteCode) async => (await _api.post('/groups/join', {'inviteCode': inviteCode}))['name'];

  Future<GroupDetail> detail(int id, {int? month, int? year}) async =>
      GroupDetail.fromJson(await _api.get('/groups/$id', query: {'month': month, 'year': year}));

  Future<void> leave(int id) => _api.post('/groups/$id/leave');
  Future<void> removeMember(int id, int userId) => _api.delete('/groups/$id/members/$userId');
  Future<void> delete(int id) => _api.delete('/groups/$id');
}
