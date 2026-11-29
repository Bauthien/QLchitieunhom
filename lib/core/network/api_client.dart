import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../config/api_config.dart';

/// Lỗi trả về từ API (đã dịch sang câu thông báo tiếng Việt).
class ApiException implements Exception {
  final String message;
  final int statusCode;
  final Map<String, dynamic>? data;

  ApiException(this.message, {this.statusCode = 0, this.data});

  /// Mã lỗi riêng do backend trả về, ví dụ "EMAIL_NOT_VERIFIED".
  String? get code => data?['code'] as String?;

  @override
  String toString() => message;
}

/// HTTP client dùng chung cho toàn bộ app: tự gắn JWT, parse JSON, chuẩn hóa lỗi.
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const _timeout = Duration(seconds: 20);

  String? token;

  /// Gọi khi token hết hạn / tài khoản bị khóa (401) để đăng xuất.
  void Function()? onUnauthorized;

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final q = <String, String>{};
    query?.forEach((k, v) {
      if (v != null && v.toString().isNotEmpty) q[k] = v.toString();
    });
    return Uri.parse('${ApiConfig.baseUrl}/api$path').replace(queryParameters: q.isEmpty ? null : q);
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => http.get(_uri(path, query), headers: _headers));

  Future<dynamic> post(String path, [Object? body]) =>
      _send(() => http.post(_uri(path), headers: _headers, body: jsonEncode(body ?? {})));

  Future<dynamic> put(String path, [Object? body]) =>
      _send(() => http.put(_uri(path), headers: _headers, body: jsonEncode(body ?? {})));

  Future<dynamic> delete(String path) => _send(() => http.delete(_uri(path), headers: _headers));

  /// DELETE kèm nội dung JSON (VD: xóa tài khoản cần mật khẩu).
  Future<dynamic> deleteWithBody(String path, Object body) =>
      _send(() => http.delete(_uri(path), headers: _headers, body: jsonEncode(body)));

  /// Gửi form có file ảnh (multipart/form-data) - dùng cho thêm/sửa danh mục, sản phẩm.
  /// [images]: nhiều ảnh cùng tên trường "images" (ví dụ ảnh minh chứng trả hàng).
  Future<dynamic> multipart(String method, String path, Map<String, String> fields, {XFile? image, List<XFile> images = const []}) {
    return _send(() async {
      final req = http.MultipartRequest(method, _uri(path));
      if (token != null) req.headers['Authorization'] = 'Bearer $token';
      req.fields.addAll(fields);
      if (image != null) {
        final bytes = await image.readAsBytes();
        req.files.add(http.MultipartFile.fromBytes('image', bytes, filename: image.name));
      }
      for (final img in images) {
        req.files.add(http.MultipartFile.fromBytes('images', await img.readAsBytes(), filename: img.name));
      }
      return http.Response.fromStream(await req.send());
    });
  }

  Future<dynamic> _send(Future<http.Response> Function() call) async {
    http.Response res;
    try {
      res = await call().timeout(_timeout);
    } on TimeoutException {
      throw ApiException('Máy chủ phản hồi quá lâu, vui lòng thử lại');
    } catch (_) {
      throw ApiException(
        'Không kết nối được máy chủ (${ApiConfig.baseUrl}).\nHãy chắc chắn backend đang chạy.',
      );
    }

    final text = utf8.decode(res.bodyBytes);
    dynamic data;
    if (text.isNotEmpty) {
      try {
        data = jsonDecode(text);
      } catch (_) {
        data = null;
      }
    }

    if (res.statusCode >= 200 && res.statusCode < 300) return data;

    final map = data is Map<String, dynamic> ? data : null;
    if (res.statusCode == 401 && token != null) onUnauthorized?.call();
    throw ApiException(_messageOf(map, res.statusCode), statusCode: res.statusCode, data: map);
  }

  static String _messageOf(Map<String, dynamic>? map, int status) {
    if (map != null) {
      if (map['message'] is String) return map['message'];
      // Lỗi validate mặc định của ASP.NET: { errors: { Field: ["msg"] } }
      final errors = map['errors'];
      if (errors is Map && errors.isNotEmpty) {
        final first = errors.values.first;
        if (first is List && first.isNotEmpty) return first.first.toString();
      }
      if (map['title'] is String) return map['title'];
    }
    switch (status) {
      case 401:
        return 'Phiên đăng nhập đã hết hạn';
      case 403:
        return 'Bạn không có quyền thực hiện chức năng này';
      case 404:
        return 'Không tìm thấy dữ liệu';
      default:
        return 'Đã xảy ra lỗi ($status)';
    }
  }
}
