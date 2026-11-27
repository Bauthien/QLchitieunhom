import 'package:flutter/foundation.dart';

/// Địa chỉ backend ASP.NET Core API (thư mục backend/).
///
/// - Chạy Web (Chrome) / Windows : http://localhost:5080
/// - Máy ảo Android               : http://10.0.2.2:5080 (10.0.2.2 = localhost của máy tính)
/// - Điện thoại thật (cùng Wi-Fi) : `flutter run --dart-define=API_URL=http://IP_MAY_TINH:5080`
/// - Bản web do backend phục vụ (chia sẻ qua ngrok): gọi về chính địa chỉ đang mở trang
class ApiConfig {
  static const String _override = String.fromEnvironment('API_URL');

  static String get baseUrl {
    if (_override.isNotEmpty) return _override;
    if (kIsWeb) {
      final page = Uri.base;
      // flutter run -d chrome mở trang ở cổng ngẫu nhiên trên localhost -> backend vẫn ở cổng 5080
      final devServer = (page.host == 'localhost' || page.host == '127.0.0.1') && page.port != 5080;
      return devServer ? 'http://localhost:5080' : page.origin;
    }
    if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:5080';
    return 'http://localhost:5080';
  }

  /// Ảnh trên server trả về dạng "/uploads/..." => ghép thêm baseUrl.
  static String? imageUrl(String? path) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http')) return path;
    return '$baseUrl$path';
  }
}
