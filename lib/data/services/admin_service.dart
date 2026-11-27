import '../../core/network/api_client.dart';
import '../models/models.dart';

/// [ADMIN] Quản lý người dùng, đơn hàng, thống kê: /api/admin/...
class AdminService {
  final _api = ApiClient.instance;

  // ---------- Thống kê ----------
  Future<AdminStats> stats() async => AdminStats.fromJson(await _api.get('/admin/stats'));

  // ---- Cập nhật bản web đang chia sẻ ----
  Future<Map<String, dynamic>> updateStatus() async =>
      Map<String, dynamic>.from(await _api.get('/admin/system/update'));
  Future<void> startUpdate(String mode) => _api.post('/admin/system/update', {'mode': mode});

  // ---------- Người dùng (member + role) ----------
  Future<Paged<AppUser>> users({String? search, String? role, int page = 1, int pageSize = 10}) async =>
      Paged.fromJson(await _api.get('/admin/users', query: {'search': search, 'role': role, 'page': page, 'pageSize': pageSize}), AppUser.fromJson);

  Future<void> createUser({required String fullName, required String email, required String password, String? phone, required String role}) =>
      _api.post('/admin/users', {'fullName': fullName, 'email': email, 'password': password, 'phone': phone, 'role': role});

  Future<void> updateRole(int id, String role) => _api.put('/admin/users/$id/role', {'role': role});
  Future<void> setLocked(int id, bool locked) => _api.put('/admin/users/$id/lock', {'isLocked': locked});
  Future<void> deleteUser(int id) => _api.delete('/admin/users/$id');

  // ---------- Đơn hàng ----------
  Future<Paged<Order>> orders({String? search, String? status, DateTime? from, DateTime? to, int page = 1, int pageSize = 10}) async {
    String? d(DateTime? x) => x == null ? null : '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    return Paged.fromJson(
      await _api.get('/admin/orders', query: {'search': search, 'status': status, 'from': d(from), 'to': d(to), 'page': page, 'pageSize': pageSize}),
      Order.fromJson,
    );
  }

  Future<Order> updateOrderStatus(int id, String status) async =>
      Order.fromJson(await _api.put('/admin/orders/$id/status', {'status': status}));
}
