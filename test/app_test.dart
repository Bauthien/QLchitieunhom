import 'package:flutter_test/flutter_test.dart';
import 'package:qlchitieunhom/core/utils/formatters.dart';
import 'package:qlchitieunhom/core/utils/validators.dart';
import 'package:qlchitieunhom/data/models/models.dart';

void main() {
  group('Validators', () {
    test('email', () {
      expect(Validators.email('a@b.com'), isNull);
      expect(Validators.email('abc'), isNotNull);
      expect(Validators.email(''), isNotNull);
    });
    test('password tối thiểu 6 ký tự', () {
      expect(Validators.password('12345'), isNotNull);
      expect(Validators.password('123456'), isNull);
    });
    test('số điện thoại', () {
      expect(Validators.phone('0901234567'), isNull);
      expect(Validators.phone('12345'), isNotNull);
      expect(Validators.phone('', required: false), isNull);
    });
    test('parseNumber bỏ dấu chấm phân cách', () {
      expect(Validators.parseNumber('185.000'), 185000);
    });
  });

  group('Formatters', () {
    test('tiền VND', () => expect(Fmt.money(185000), '185.000 ₫'));
    test('nhãn trạng thái', () {
      expect(OrderStatusInfo.of('Pending').label, 'Chờ xác nhận');
      expect(OrderStatusInfo.of('Completed').label, 'Hoàn thành');
    });
  });

  group('Models', () {
    test('Paged.fromJson + Product.fromJson', () {
      final paged = Paged.fromJson({
        'items': [
          {'id': 1, 'name': 'Gạo', 'price': 185000, 'stock': 3, 'unit': 'túi', 'categoryId': 1, 'categoryName': 'Thực phẩm', 'createdAt': '2026-11-26T08:00:00'}
        ],
        'page': 1,
        'pageSize': 10,
        'totalItems': 1,
        'totalPages': 1,
      }, Product.fromJson);
      expect(paged.items.single.name, 'Gạo');
      expect(paged.items.single.inStock, isTrue);
    });
    test('Order.canPayOnline', () {
      Order make(String method, bool paid, String status) => Order.fromJson({
            'id': 1, 'code': 'DH1', 'userId': 1, 'receiverName': '', 'phone': '', 'address': '',
            'totalAmount': 1000, 'paymentMethod': method, 'isPaid': paid, 'status': status, 'createdAt': '2026-11-26T08:00:00',
          });
      expect(make('VIETQR', false, 'Pending').canPayOnline, isTrue);
      expect(make('COD', false, 'Pending').canPayOnline, isFalse);
      expect(make('VNPAY', true, 'Pending').canPayOnline, isFalse);
      expect(make('VNPAY', false, 'Cancelled').canPayOnline, isFalse);
    });
  });
}
