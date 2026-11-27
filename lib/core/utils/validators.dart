/// Hàm kiểm tra dữ liệu nhập trên form.
class Validators {
  static String? required(String? v, [String field = 'thông tin này']) =>
      (v == null || v.trim().isEmpty) ? 'Vui lòng nhập $field' : null;

  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return 'Vui lòng nhập email';
    final ok = RegExp(r'^[\w\.\-+]+@[\w\-]+(\.[\w\-]+)+$').hasMatch(v.trim());
    return ok ? null : 'Email không hợp lệ';
  }

  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Vui lòng nhập mật khẩu';
    if (v.length < 6) return 'Mật khẩu tối thiểu 6 ký tự';
    return null;
  }

  static String? phone(String? v, {bool required = true}) {
    if (v == null || v.trim().isEmpty) return required ? 'Vui lòng nhập số điện thoại' : null;
    return RegExp(r'^0\d{9,10}$').hasMatch(v.trim()) ? null : 'Số điện thoại không hợp lệ';
  }

  static String? positiveNumber(String? v, String field) {
    if (v == null || v.trim().isEmpty) return 'Vui lòng nhập $field';
    final n = num.tryParse(v.replaceAll('.', '').replaceAll(',', ''));
    if (n == null || n <= 0) return '$field phải lớn hơn 0';
    return null;
  }

  /// "185.000" -> 185000
  static num parseNumber(String v) => num.tryParse(v.replaceAll('.', '').replaceAll(',', '').trim()) ?? 0;
}
