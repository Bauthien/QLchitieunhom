import '../../core/network/api_client.dart';
import '../models/models.dart';

/// [MEMBER] Ngân sách cá nhân: /api/me/budget
class MeService {
  final _api = ApiClient.instance;

  Future<PersonalBudget> budget({int? month, int? year}) async =>
      PersonalBudget.fromJson(await _api.get('/me/budget', query: {'month': month, 'year': year}));

  /// 0 = tắt ngân sách cá nhân.
  Future<void> setBudget(num monthlyLimit) => _api.put('/me/budget', {'monthlyLimit': monthlyLimit});
}
