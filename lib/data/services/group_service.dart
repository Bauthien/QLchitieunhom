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

  /// Trưởng nhóm sửa tên, mô tả, ngân sách tháng.
  Future<void> update(int id, {required String name, String? description, required num monthlyBudget}) =>
      _api.put('/groups/$id', {'name': name, 'description': description, 'monthlyBudget': monthlyBudget});

  /// Đơn hàng của nhóm trong tháng, mới nhất trước, 10 đơn mỗi trang.
  Future<Paged<Order>> orders(int id, {required int month, required int year, int page = 1}) async => Paged.fromJson(
      await _api.get('/groups/$id/orders', query: {'month': month, 'year': year, 'page': page, 'pageSize': 10}), Order.fromJson);

  // ---------- Quỹ nhóm ----------
  Future<GroupFund> fund(int id, {int page = 1}) async =>
      GroupFund.fromJson(await _api.get('/groups/$id/fund', query: {'page': page, 'pageSize': 10}));

  /// Tạo lệnh nạp quỹ, trả về giao dịch (chờ chuyển khoản) và mã VietQR.
  Future<({FundTransaction transaction, PaymentInfo payment})> topUp(int id, num amount) async {
    final j = await _api.post('/groups/$id/fund/topup', {'amount': amount});
    return (transaction: FundTransaction.fromJson(j['transaction']), payment: PaymentInfo.fromJson(j['payment']));
  }

  /// Giả lập ngân hàng báo đã nhận tiền (demo). Trả về số dư quỹ mới.
  Future<double> simulateTopUp(int id, int txId) async =>
      ((await _api.post('/groups/$id/fund/topup/$txId/simulate'))['balance'] as num).toDouble();

  Future<void> cancelTopUp(int id, int txId) => _api.delete('/groups/$id/fund/topup/$txId');

  /// Thêm bạn bè thẳng vào nhóm. Trả về câu thông báo của server.
  Future<String> addMembers(int id, List<int> userIds) async =>
      (await _api.post('/groups/$id/members', {'userIds': userIds}))['message'];

  Future<void> leave(int id) => _api.post('/groups/$id/leave');
  Future<void> removeMember(int id, int userId) => _api.delete('/groups/$id/members/$userId');
  Future<void> delete(int id) => _api.delete('/groups/$id');
}
