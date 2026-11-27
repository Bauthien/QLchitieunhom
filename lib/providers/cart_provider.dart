import 'package:flutter/foundation.dart';

import '../data/models/models.dart';
import '../data/services/order_service.dart';

/// [MEMBER] Giỏ hàng: dữ liệu lưu trên server, provider giữ bản sao để hiển thị
/// số lượng trên icon giỏ hàng ở mọi màn hình.
class CartProvider extends ChangeNotifier {
  final _service = OrderService();
  Cart _cart = const Cart();
  bool _loading = false;

  Cart get cart => _cart;
  int get count => _cart.totalQuantity;
  bool get loading => _loading;

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    try {
      _cart = await _service.cart();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> add(int productId, {int quantity = 1}) async => _set(await _service.addToCart(productId, quantity: quantity));
  Future<void> updateQuantity(int itemId, int quantity) async => _set(await _service.updateCartItem(itemId, quantity));
  Future<void> remove(int itemId) async => _set(await _service.removeCartItem(itemId));
  Future<void> clear() async => _set(await _service.clearCart());

  /// Sau khi đặt hàng thành công, server đã làm trống giỏ.
  void markEmpty() => _set(const Cart());

  void reset() {
    _cart = const Cart();
    notifyListeners();
  }

  void _set(Cart c) {
    _cart = c;
    notifyListeners();
  }
}
