import 'package:image_picker/image_picker.dart';

import '../../core/network/api_client.dart';
import '../models/models.dart';

/// [MEMBER] Nhóm chi tiêu: /api/groups
class GroupService {
  final _api = ApiClient.instance;

  Future<List<GroupSummary>> myGroups() async =>
      (await _api.get('/groups') as List).map((e) => GroupSummary.fromJson(e)).toList();

  Future<void> create({required String name, String? description, required num monthlyBudget}) =>
      _api.post('/groups', {'name': name, 'description': description, 'monthlyBudget': monthlyBudget});

  static String? _date(DateTime? d) =>
      d == null ? null : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<String> join(String inviteCode) async => (await _api.post('/groups/join', {'inviteCode': inviteCode}))['name'];

  Future<GroupDetail> detail(int id, {int? month, int? year}) async =>
      GroupDetail.fromJson(await _api.get('/groups/$id', query: {'month': month, 'year': year}));

  /// Trưởng nhóm / phó nhóm sửa tên, mô tả, ngân sách tháng / tuần, thời gian hoạt động.
  Future<void> update(int id,
          {required String name, String? description, required num monthlyBudget, num weeklyBudget = 0, DateTime? startDate, DateTime? endDate}) =>
      _api.put('/groups/$id', {
        'name': name,
        'description': description,
        'monthlyBudget': monthlyBudget,
        'weeklyBudget': weeklyBudget,
        'startDate': _date(startDate),
        'endDate': _date(endDate),
      });

  Future<void> updateAvatar(int id, XFile image) => _api.multipart('POST', '/groups/$id/avatar', {}, image: image);
  Future<void> setCoAdmin(int id, int userId, bool value) => _api.put('/groups/$id/members/$userId/coadmin', {'isCoAdmin': value});
  Future<void> setCategoryBudgets(int id, List<({String category, double limit})> items) =>
      _api.put('/groups/$id/category-budgets', [for (final i in items) {'category': i.category, 'monthlyLimit': i.limit}]);

  /// Nhật ký nhóm; [userId] để xem riêng hoạt động của một thành viên.
  Future<Paged<GroupActivityItem>> activities(int id, {int page = 1, int? userId}) async => Paged.fromJson(
      await _api.get('/groups/$id/activities', query: {'page': page, 'pageSize': 20, 'userId': userId}), GroupActivityItem.fromJson);

  // ---------- Thu chi tự ghi ----------
  /// Lịch sử thu chi: [month] null = cả năm; tìm theo nội dung, lọc theo loại / danh mục / người trả.
  Future<Paged<GroupExpense>> expenses(int id,
          {int? month, required int year, int page = 1, String? search, String? type, String? category, int? paidById}) async =>
      Paged.fromJson(
          await _api.get('/groups/$id/expenses', query: {
            'month': month,
            'year': year,
            'page': page,
            'pageSize': 10,
            'search': search,
            'type': type,
            'category': category,
            'paidById': paidById,
          }),
          GroupExpense.fromJson);

  Future<ExpenseSummary> expenseSummary(int id, {required int month, required int year}) async =>
      ExpenseSummary.fromJson(await _api.get('/groups/$id/expenses/summary', query: {'month': month, 'year': year}));

  Future<void> uploadReceipt(int groupId, int id, XFile image) => _api.multipart('POST', '/groups/$groupId/expenses/$id/receipt', {}, image: image);
  Future<void> deleteReceipt(int groupId, int id) => _api.delete('/groups/$groupId/expenses/$id/receipt');

  /// Thống kê thu chi: period = day / week / month / year.
  Future<GroupStats> stats(int id, {required String period, required int year, required int month}) async =>
      GroupStats.fromJson(await _api.get('/groups/$id/stats', query: {'period': period, 'year': year, 'month': month}));

  /// [shares]: (userId, value). value là số tiền / % / số phần tùy [splitMode]; chia đều thì bỏ qua.
  Map<String, dynamic> _expenseBody(String type, String title, num amount, String category, int paidById, DateTime date,
          String splitMode, String? note, List<(int, num)> shares) =>
      {
        'type': type,
        'title': title,
        'amount': amount,
        'category': category,
        'paidById': paidById,
        'date': _date(date),
        'splitMode': splitMode,
        'note': note,
        'shares': [for (final s in shares) {'userId': s.$1, 'value': s.$2}],
      };

  /// Lưu khoản thu chi, trả về id (để đính kèm ảnh hóa đơn sau khi lưu).
  Future<int> saveExpense(int groupId,
          {int? id,
          required String type,
          required String title,
          required num amount,
          required String category,
          required int paidById,
          required DateTime date,
          required String splitMode,
          String? note,
          required List<(int, num)> shares}) =>
      (id == null
              ? _api.post('/groups/$groupId/expenses', _expenseBody(type, title, amount, category, paidById, date, splitMode, note, shares))
              : _api.put('/groups/$groupId/expenses/$id', _expenseBody(type, title, amount, category, paidById, date, splitMode, note, shares)))
          .then((j) => j['id'] as int);

  Future<void> deleteExpense(int groupId, int id) => _api.delete('/groups/$groupId/expenses/$id');

  // ---------- Công nợ ----------
  Future<GroupDebts> debts(int id) async => GroupDebts.fromJson(await _api.get('/groups/$id/debts'));

  /// [fromUserId] null: mình là người trả. Mình là người nhận thì điền người đã trả mình.
  Future<String> settle(int id, {int? fromUserId, required int toUserId, required num amount, String? note}) async =>
      (await _api.post('/groups/$id/debts/settlements', {'fromUserId': fromUserId, 'toUserId': toUserId, 'amount': amount, 'note': note}))['message'];
  /// Nhắc người đang nợ mình trả tiền (họ nhận thông báo).
  Future<String> remind(int id, int userId) async => (await _api.post('/groups/$id/debts/remind/$userId'))['message'];
  Future<void> confirmSettlement(int id, int settlementId) => _api.post('/groups/$id/debts/settlements/$settlementId/confirm');
  Future<void> deleteSettlement(int id, int settlementId) => _api.delete('/groups/$id/debts/settlements/$settlementId');

  /// Đường dẫn tạm (5 phút) để mở báo cáo Excel / PDF trong tab mới.
  Future<({String excel, String pdf})> reportLinks(int id, {required int month, required int year}) async {
    final j = await _api.post('/groups/$id/report-link?month=$month&year=$year');
    return (excel: j['csvUrl'] as String, pdf: j['pdfUrl'] as String);
  }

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

  /// Đổi mã mời (trưởng / phó nhóm). Trả về mã mới.
  Future<String> renewInviteCode(int id) async => (await _api.post('/groups/$id/invite-code'))['inviteCode'];

  /// Trưởng nhóm chuyển quyền cho thành viên khác.
  Future<String> transferOwner(int id, int userId) async => (await _api.put('/groups/$id/owner/$userId'))['message'];

  /// Nhóm đã rời nhưng còn công nợ / khoản trả nợ đang chờ.
  Future<List<({int id, String name, double net, int pending})>> formerGroups() async => [
    for (final j in (await _api.get('/groups/former')) as List)
      (id: j['id'] as int, name: j['name'] as String, net: (j['net'] as num).toDouble(), pending: j['pending'] as int),
  ];

  /// Trưởng nhóm trả lại toàn bộ tiền quỹ còn lại cho người đã nạp.
  Future<String> returnFund(int id) async => (await _api.post('/groups/$id/fund/return'))['message'];
  Future<void> removeMember(int id, int userId) => _api.delete('/groups/$id/members/$userId');
  Future<void> delete(int id) => _api.delete('/groups/$id');
}
