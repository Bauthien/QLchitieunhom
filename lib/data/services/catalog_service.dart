import 'package:image_picker/image_picker.dart';

import '../../core/network/api_client.dart';
import '../local/local_db.dart';
import '../models/models.dart';

/// Danh mục + sản phẩm: /api/categories, /api/products
/// Hàm xem: dùng cho MEMBER (trang chủ). Hàm thêm/sửa/xóa: dùng cho ADMIN.
class CatalogService {
  final _api = ApiClient.instance;

  // ---------- Danh mục ----------
  Future<List<Category>> categories({String? search}) async {
    final noSearch = search == null || search.trim().isEmpty;
    final res = await _withOfflineCache(noSearch ? 'categories' : null, () => _api.get('/categories', query: {'search': search})) as List;
    return res.map((e) => Category.fromJson(e)).toList();
  }

  /// Gọi API; thành công thì lưu bản sao vào SQLite. Mất mạng (statusCode = 0) thì đọc lại bản sao đó.
  /// [key] = null nghĩa là không cache (VD: kết quả tìm kiếm).
  Future<dynamic> _withOfflineCache(String? key, Future<dynamic> Function() call) async {
    try {
      final res = await call();
      if (key != null) {
        try {
          await LocalDb.instance.saveCache(key, res);
        } catch (_) {
          /* lỗi SQLite không được làm hỏng việc gọi API */
        }
      }
      return res;
    } on ApiException catch (e) {
      if (key == null || e.statusCode != 0) rethrow;
      final cached = await LocalDb.instance.readCache(key).catchError((_) => null);
      if (cached == null) rethrow;
      return cached;
    }
  }

  Future<Category> createCategory({required String name, String? description, XFile? image}) async =>
      Category.fromJson(await _api.multipart('POST', '/categories', {'name': name, 'description': description ?? ''}, image: image));

  Future<Category> updateCategory(int id, {required String name, String? description, XFile? image, bool removeImage = false}) async =>
      Category.fromJson(
        await _api.multipart('PUT', '/categories/$id', {
          'name': name,
          'description': description ?? '',
          'removeImage': removeImage.toString(),
        }, image: image),
      );

  Future<void> deleteCategory(int id) => _api.delete('/categories/$id');

  // ---------- Sản phẩm ----------
  /// sort: newest | price_asc | price_desc | name
  Future<Paged<Product>> products({int? categoryId, String? search, String sort = 'newest', int page = 1, int pageSize = 10}) async {
    final noSearch = search == null || search.trim().isEmpty;
    final key = noSearch ? 'products?cat=${categoryId ?? ''}&sort=$sort&page=$page&size=$pageSize' : null;
    final res = await _withOfflineCache(
      key,
      () => _api.get('/products', query: {'categoryId': categoryId, 'search': search, 'sort': sort, 'page': page, 'pageSize': pageSize}),
    );
    return Paged.fromJson(res, Product.fromJson);
  }

  Future<Product> product(int id) async => Product.fromJson(await _api.get('/products/$id'));

  Future<Paged<Product>> related(int id, {int page = 1, int pageSize = 4}) async =>
      Paged.fromJson(await _api.get('/products/$id/related', query: {'page': page, 'pageSize': pageSize}), Product.fromJson);

  Map<String, String> _productFields(String name, String? description, num price, int stock, String unit, int categoryId) => {
    'name': name,
    'description': description ?? '',
    'price': price.toString(),
    'stock': stock.toString(),
    'unit': unit,
    'categoryId': categoryId.toString(),
  };

  Future<Product> createProduct({
    required String name,
    String? description,
    required num price,
    required int stock,
    required String unit,
    required int categoryId,
    required XFile image,
  }) async => Product.fromJson(
    await _api.multipart('POST', '/products', _productFields(name, description, price, stock, unit, categoryId), image: image),
  );

  Future<Product> updateProduct(
    int id, {
    required String name,
    String? description,
    required num price,
    required int stock,
    required String unit,
    required int categoryId,
    XFile? image,

    /// true: quay về ảnh trước lần đổi gần nhất (server giữ lại 1 ảnh cũ).
    bool restorePreviousImage = false,
  }) async => Product.fromJson(
    await _api.multipart('PUT', '/products/$id', {
      ..._productFields(name, description, price, stock, unit, categoryId),
      if (restorePreviousImage) 'restorePreviousImage': 'true',
    }, image: image),
  );

  Future<void> deleteProduct(int id) => _api.delete('/products/$id');
}
