import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import '../models/models.dart';

/// [CƠ SỞ DỮ LIỆU CỤC BỘ - SQLite] Lưu dữ liệu ngay trên máy người dùng.
///
/// Dữ liệu chính (tài khoản, sản phẩm, đơn hàng...) vẫn nằm ở SQL Server qua API.
/// SQLite dùng cho những thứ thuộc về riêng từng máy:
///  - search_history : lịch sử tìm kiếm (màn hình Tìm kiếm)
///  - recent_products: sản phẩm đã xem gần đây (Trang chủ)
///  - api_cache      : bản sao danh mục + sản phẩm mới nhất, để mở app khi mất mạng vẫn xem được
///
/// Android/iOS dùng sqflite; Windows/Linux/macOS dùng sqflite_common_ffi;
/// Web (Chrome) dùng sqflite_common_ffi_web (SQLite biên dịch sang WebAssembly).
class LocalDb {
  LocalDb._();
  static final LocalDb instance = LocalDb._();

  static const _dbName = 'qlchitieunhom_local.db';
  static const _version = 1;
  static const maxHistory = 10;
  static const maxRecent = 12;

  Database? _db;

  /// Chỉ dùng trong test: gán factory khác (VD: databaseFactoryFfi) thay cho factory theo nền tảng.
  @visibleForTesting
  static DatabaseFactory? factoryOverride;

  Future<Database> get db async => _db ??= await _open();

  Future<Database> _open() async {
    final DatabaseFactory factory;
    if (factoryOverride != null) {
      factory = factoryOverride!;
    } else if (kIsWeb) {
      factory = databaseFactoryFfiWeb;
    } else if (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      sqfliteFfiInit();
      factory = databaseFactoryFfi;
    } else {
      factory = sqflite.databaseFactorySqflitePlugin;
    }
    final path = kIsWeb ? _dbName : p.join(await factory.getDatabasesPath(), _dbName);
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(version: _version, onCreate: _onCreate),
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE search_history (
        keyword     TEXT PRIMARY KEY,
        searched_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE recent_products (
        product_id INTEGER PRIMARY KEY,
        data       TEXT NOT NULL,
        viewed_at  INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE api_cache (
        cache_key TEXT PRIMARY KEY,
        data      TEXT NOT NULL,
        saved_at  INTEGER NOT NULL
      )''');
  }

  int get _now => DateTime.now().millisecondsSinceEpoch;

  // ---------------- Lịch sử tìm kiếm ----------------
  Future<List<String>> searchHistory() async {
    final rows = await (await db).query('search_history', orderBy: 'searched_at DESC', limit: maxHistory);
    return rows.map((r) => r['keyword'] as String).toList();
  }

  /// Thêm (hoặc đưa lên đầu) một từ khóa, chỉ giữ [maxHistory] từ khóa gần nhất.
  Future<void> addSearch(String keyword) async {
    final k = keyword.trim();
    if (k.isEmpty) return;
    final d = await db;
    await d.insert('search_history', {'keyword': k, 'searched_at': _now}, conflictAlgorithm: ConflictAlgorithm.replace);
    await d.rawDelete(
      'DELETE FROM search_history WHERE keyword NOT IN '
      '(SELECT keyword FROM search_history ORDER BY searched_at DESC LIMIT ?)',
      [maxHistory],
    );
  }

  Future<void> removeSearch(String keyword) async =>
      (await db).delete('search_history', where: 'keyword = ?', whereArgs: [keyword]);

  Future<void> clearSearchHistory() async => (await db).delete('search_history');

  // ---------------- Sản phẩm đã xem ----------------
  Future<List<Product>> recentProducts() async {
    final rows = await (await db).query('recent_products', orderBy: 'viewed_at DESC', limit: maxRecent);
    return rows.map((r) => Product.fromJson(jsonDecode(r['data'] as String))).toList();
  }

  Future<void> addRecentProduct(Product product) async {
    final d = await db;
    await d.insert(
      'recent_products',
      {'product_id': product.id, 'data': jsonEncode(product.toJson()), 'viewed_at': _now},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await d.rawDelete(
      'DELETE FROM recent_products WHERE product_id NOT IN '
      '(SELECT product_id FROM recent_products ORDER BY viewed_at DESC LIMIT ?)',
      [maxRecent],
    );
  }

  /// Sản phẩm bị admin xóa thì bỏ khỏi danh sách đã xem.
  Future<void> removeRecentProduct(int productId) async =>
      (await db).delete('recent_products', where: 'product_id = ?', whereArgs: [productId]);

  Future<void> clearRecentProducts() async => (await db).delete('recent_products');

  // ---------------- Cache dữ liệu API (xem khi offline) ----------------
  Future<void> saveCache(String key, Object json) async => (await db).insert(
        'api_cache',
        {'cache_key': key, 'data': jsonEncode(json), 'saved_at': _now},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<dynamic> readCache(String key) async {
    final rows = await (await db).query('api_cache', where: 'cache_key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : jsonDecode(rows.first['data'] as String);
  }

  /// Xóa toàn bộ dữ liệu cục bộ (khi đăng xuất), để người sau dùng máy không thấy lịch sử của người trước.
  Future<void> clearAll() async {
    final d = await db;
    await d.delete('search_history');
    await d.delete('recent_products');
    await d.delete('api_cache');
  }
}
