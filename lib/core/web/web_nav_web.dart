import 'package:web/web.dart' as web;

/// Mở một địa chỉ khác ngay trong tab hiện tại (dùng cho đăng nhập Zalo).
void redirectTo(String url) => web.window.location.href = url;

/// Lấy kết quả đăng nhập Zalo (VD: "zalo_token=..."). Đoạn script trong web/index.html đã cất nó
/// vào sessionStorage và xóa khỏi thanh địa chỉ trước khi Flutter khởi động. Đọc xong thì xóa luôn.
String takeUrlFragment() {
  final saved = web.window.sessionStorage.getItem('zalo_result');
  if (saved == null) return '';
  web.window.sessionStorage.removeItem('zalo_result');
  return saved;
}

/// Mở địa chỉ trong tab mới (báo cáo Excel / PDF).
void openInNewTab(String url) => web.window.open(url, '_blank');
