import 'package:flutter_test/flutter_test.dart';
import 'package:qlchitieunhom/data/local/local_db.dart';
import 'package:qlchitieunhom/data/models/models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Product _p(int id) => Product(
      id: id, name: 'SP $id', price: 1000.0 * id, stock: 5, unit: 'cái',
      categoryId: 1, categoryName: 'Đồ ăn', createdAt: DateTime.utc(2026, 1, id),
    );

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    LocalDb.factoryOverride = databaseFactoryFfi; // chạy SQLite thật trên máy test
  });
  final db = LocalDb.instance;
  setUp(() => db.clearAll());

  test('Lịch sử tìm kiếm: mới nhất lên đầu, không trùng, giới hạn 10', () async {
    for (var i = 1; i <= 12; i++) {
      await db.addSearch('kw$i');
      await Future.delayed(const Duration(milliseconds: 2));
    }
    await db.addSearch('kw5'); // tìm lại -> đưa lên đầu
    final h = await db.searchHistory();
    expect(h.length, LocalDb.maxHistory);
    expect(h.first, 'kw5');
    expect(h.toSet().length, h.length);
    await db.removeSearch('kw5');
    expect(await db.searchHistory(), isNot(contains('kw5')));
  });

  test('Sản phẩm đã xem: lưu và đọc lại đúng dữ liệu', () async {
    await db.addRecentProduct(_p(1));
    await Future.delayed(const Duration(milliseconds: 2));
    await db.addRecentProduct(_p(2));
    final list = await db.recentProducts();
    expect(list.map((e) => e.id), [2, 1]);
    expect(list.first.price, 2000);
    expect(list.first.categoryName, 'Đồ ăn');
    await db.removeRecentProduct(2);
    expect((await db.recentProducts()).map((e) => e.id), [1]);
  });

  test('Cache API: lưu JSON và đọc lại', () async {
    await db.saveCache('categories', [{'id': 1, 'name': 'Đồ ăn'}]);
    final c = await db.readCache('categories') as List;
    expect(c.first['name'], 'Đồ ăn');
    expect(await db.readCache('khong-co'), isNull);
  });
}
