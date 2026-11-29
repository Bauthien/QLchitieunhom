/// Ngoài web: không có thanh địa chỉ để chuyển trang / đọc.
void redirectTo(String url) {}

/// Ngoài web: không có phần "#..." của địa chỉ.
String takeUrlFragment() => '';

/// Ngoài web: chưa hỗ trợ mở tab mới.
void openInNewTab(String url) {}
