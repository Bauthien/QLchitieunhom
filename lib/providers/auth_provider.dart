import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/api_config.dart';
import '../core/network/api_client.dart';
import '../core/network/realtime_service.dart';
import '../data/local/local_db.dart';
import '../data/models/models.dart';
import '../data/services/auth_service.dart';
import '../core/web/web_nav.dart';

/// Trạng thái đăng nhập. Lưu JWT vào SharedPreferences để mở lại app không phải đăng nhập lại.
class AuthProvider extends ChangeNotifier {
  static const _tokenKey = 'auth_token';
  final _service = AuthService();

  AppUser? _user;
  bool _initialized = false;

  /// Lỗi đăng nhập mang về từ trang Zalo, màn hình đăng nhập hiện ra rồi xóa.
  String? pendingLoginError;

  AppUser? get user => _user;
  bool get initialized => _initialized;
  bool get isLoggedIn => _user != null;
  bool get isAdmin => _user?.isAdmin ?? false;

  AuthProvider() {
    ApiClient.instance.onUnauthorized = () => logout();
  }

  /// Khôi phục phiên đăng nhập khi mở app.
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    // Vừa đăng nhập Zalo xong: server chuyển về app kèm "#zalo_token=..." (hoặc "#zalo_error=...")
    if (kIsWeb) {
      final params = Uri.splitQueryString(takeUrlFragment());
      if (params['zalo_token'] != null) await prefs.setString(_tokenKey, params['zalo_token']!);
      if (params['zalo_error'] != null) pendingLoginError = params['zalo_error'];
    }
    final token = prefs.getString(_tokenKey);
    if (token != null) {
      ApiClient.instance.token = token;
      try {
        _user = await _service.me();
        RealtimeService.instance.connect(token);
      } catch (_) {
        ApiClient.instance.token = null;
        await prefs.remove(_tokenKey);
      }
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> _setSession(({String token, AppUser user}) s) async {
    ApiClient.instance.token = s.token;
    _user = s.user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, s.token);
    RealtimeService.instance.connect(s.token);
    notifyListeners();
  }

  Future<void> login(String email, String password) async => _setSession(await _service.login(email.trim(), password));

  Future<void> loginWithGoogle() async => _setSession(await _service.loginWithGoogle());

  /// Đăng nhập Zalo (bản web): chuyển sang trang Zalo, xong Zalo đưa về lại app (xử lý trong [init]).
  void startZaloLogin() {
    final back = '${Uri.base.origin}${Uri.base.path}';
    redirectTo('${ApiConfig.baseUrl}/api/auth/zalo/start?returnUrl=${Uri.encodeComponent(back)}');
  }

  Future<({bool enabled, String callbackUrl})> zaloConfig() => _service.zaloConfig();

  Future<void> loginWithFacebook() async => _setSession(await _service.loginWithFacebook());

  Future<String?> register({required String fullName, required String email, required String password, String? phone}) =>
      _service.register(fullName: fullName.trim(), email: email.trim(), password: password, phone: phone);

  Future<void> verifyEmail(String email, String otp) async => _setSession(await _service.verifyEmail(email, otp));

  Future<String?> resendOtp(String email, {String purpose = 'verify'}) => _service.resendOtp(email, purpose: purpose);

  Future<String?> forgotPassword(String email) => _service.forgotPassword(email.trim());

  Future<void> resetPassword(String email, String otp, String newPassword) => _service.resetPassword(email.trim(), otp.trim(), newPassword);

  Future<void> changePassword(String? current, String newPassword) async {
    final token = await _service.changePassword(current, newPassword);
    if (token != null) {
      // Token cũ hết hiệu lực sau khi đổi mật khẩu: dùng token mới để không bị đăng xuất trên máy này
      ApiClient.instance.token = token;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, token);
      RealtimeService.instance.connect(token);
    }
    await refreshMe();
  }

  Future<void> updateProfile({required String fullName, String? phone, String? address}) async {
    _user = await _service.updateProfile(fullName: fullName, phone: phone, address: address);
    notifyListeners();
  }

  Future<void> updateAvatar(XFile image) async {
    _user = await _service.uploadAvatar(image);
    notifyListeners();
  }

  Future<String?> requestEmailChange(String newEmail, String password) => _service.requestEmailChange(newEmail.trim(), password);

  Future<void> confirmEmailChange(String otp) async {
    _user = await _service.confirmEmailChange(otp.trim());
    notifyListeners();
  }

  /// Xóa tài khoản rồi đăng xuất.
  Future<void> deleteAccount({String? password, required String confirm}) async {
    await _service.deleteAccount(password: password, confirm: confirm);
    await logout();
  }

  Future<void> refreshMe() async {
    _user = await _service.me();
    notifyListeners();
  }

  Future<void> logout() async {
    RealtimeService.instance.disconnect();
    ApiClient.instance.token = null;
    _user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    try {
      await LocalDb.instance.clearAll(); // xóa lịch sử tìm kiếm, sản phẩm đã xem trong SQLite
    } catch (_) {}
    notifyListeners();
  }
}
