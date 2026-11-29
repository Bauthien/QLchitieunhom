import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/api_client.dart';
import '../models/models.dart';

/// [DÙNG CHUNG] Gọi API xác thực: /api/auth/...
class AuthService {
  final _api = ApiClient.instance;

  /// Server đã cấu hình đăng nhập Zalo chưa, và Callback URL cần khai báo trên trang Zalo.
  Future<({bool enabled, String callbackUrl})> zaloConfig() async {
    final j = await _api.get('/auth/zalo/config');
    return (enabled: j['enabled'] == true, callbackUrl: j['callbackUrl'] as String? ?? '');
  }

  Future<({String token, AppUser user})> login(String email, String password) async {
    final res = await _api.post('/auth/login', {'email': email, 'password': password});
    return _auth(res);
  }

  /// Trả về mã OTP demo (khi backend chưa cấu hình SMTP), null nếu đã gửi email thật.
  Future<String?> register({required String fullName, required String email, required String password, String? phone}) async {
    final res = await _api.post('/auth/register', {'fullName': fullName, 'email': email, 'password': password, 'phone': phone});
    return res['devOtp'] as String?;
  }

  Future<({String token, AppUser user})> verifyEmail(String email, String otp) async =>
      _auth(await _api.post('/auth/verify-email', {'email': email, 'otp': otp}));

  Future<String?> resendOtp(String email, {String purpose = 'verify'}) async {
    final res = await _api.post('/auth/resend-otp', {'email': email, 'purpose': purpose});
    return res['devOtp'] as String?;
  }

  Future<String?> forgotPassword(String email) async {
    final res = await _api.post('/auth/forgot-password', {'email': email});
    return res['devOtp'] as String?;
  }

  Future<void> resetPassword(String email, String otp, String newPassword) =>
      _api.post('/auth/reset-password', {'email': email, 'otp': otp, 'newPassword': newPassword});

  /// Đổi mật khẩu. Server đăng xuất các máy khác và trả token mới cho máy đang dùng.
  Future<String?> changePassword(String? current, String newPassword) async =>
      (await _api.post('/auth/change-password', {'currentPassword': current, 'newPassword': newPassword}))['token'];

  Future<AppUser> me() async => AppUser.fromJson(await _api.get('/auth/me'));

  Future<AppUser> updateProfile({required String fullName, String? phone, String? address}) async =>
      AppUser.fromJson(await _api.put('/auth/me', {'fullName': fullName, 'phone': phone, 'address': address}));

  /// Đổi ảnh đại diện (gửi multipart, trường "image").
  /// Đổi email bước 1: gửi OTP tới email mới. Trả về OTP demo (khi server chưa cấu hình SMTP).
  Future<String?> requestEmailChange(String newEmail, String password) async =>
      (await _api.post('/auth/me/email', {'newEmail': newEmail, 'password': password}))['devOtp'] as String?;

  /// Đổi email bước 2: nhập OTP.
  Future<AppUser> confirmEmailChange(String otp) async => AppUser.fromJson(await _api.post('/auth/me/email/confirm', {'otp': otp}));

  /// Xóa tài khoản: mật khẩu (nếu có) + gõ "XÓA".
  Future<void> deleteAccount({String? password, required String confirm}) async {
    await _api.deleteWithBody('/auth/me', {'password': password, 'confirm': confirm});
  }

  Future<AppUser> uploadAvatar(XFile image) async =>
      AppUser.fromJson(await _api.multipart('POST', '/auth/me/avatar', {}, image: image));

  /// Đăng nhập Google qua Firebase Auth -> lấy ID token -> gửi backend đổi lấy JWT của hệ thống.
  Future<({String token, AppUser user})> loginWithGoogle() {
    final provider = fb.GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
    return _firebaseLogin(provider, '/auth/google', 'Google');
  }

  /// Đăng nhập Facebook qua Firebase Auth (cùng cơ chế với Google).
  /// Cần bật Facebook trong Firebase Console -> Authentication -> Sign-in method (điền App ID + App Secret).
  Future<({String token, AppUser user})> loginWithFacebook() {
    final provider = fb.FacebookAuthProvider()
      ..addScope('email')
      ..addScope('public_profile');
    return _firebaseLogin(provider, '/auth/facebook', 'Facebook');
  }

  Future<({String token, AppUser user})> _firebaseLogin(fb.AuthProvider provider, String endpoint, String label) async {
    final auth = fb.FirebaseAuth.instance;
    final fb.UserCredential cred;
    try {
      cred = kIsWeb ? await auth.signInWithPopup(provider) : await auth.signInWithProvider(provider);
    } on fb.FirebaseAuthException catch (e) {
      throw ApiException(_firebaseMessage(e, label));
    }
    final idToken = await cred.user?.getIdToken();
    if (idToken == null) throw ApiException('Không lấy được thông tin tài khoản $label');
    await auth.signOut(); // chỉ dùng Firebase để lấy token, phiên đăng nhập do backend quản lý
    return _auth(await _api.post(endpoint, {'idToken': idToken}));
  }

  String _firebaseMessage(fb.FirebaseAuthException e, String label) => switch (e.code) {
        'popup-closed-by-user' || 'cancelled-popup-request' || 'web-context-canceled' || 'canceled' => 'Bạn đã hủy đăng nhập $label',
        'account-exists-with-different-credential' =>
          'Email này đã được dùng để đăng nhập bằng cách khác (VD: Google). Hãy đăng nhập bằng cách đó.',
        'operation-not-allowed' => 'Đăng nhập $label chưa được bật trong Firebase Console',
        'popup-blocked' => 'Trình duyệt đã chặn cửa sổ đăng nhập, hãy cho phép popup rồi thử lại',
        _ => 'Đăng nhập $label thất bại: ${e.message ?? e.code}',
      };

  ({String token, AppUser user}) _auth(dynamic res) =>
      (token: res['token'] as String, user: AppUser.fromJson(res['user']));
}
