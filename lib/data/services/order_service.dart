import '../../core/network/api_client.dart';
import '../models/models.dart';

/// [MEMBER] Giỏ hàng, đặt hàng, đơn của tôi, thanh toán: /api/cart, /api/orders
class OrderService {
  final _api = ApiClient.instance;

  // ---------- Giỏ hàng ----------
  Future<Cart> cart() async => Cart.fromJson(await _api.get('/cart'));
  Future<Cart> addToCart(int productId, {int quantity = 1}) async =>
      Cart.fromJson(await _api.post('/cart', {'productId': productId, 'quantity': quantity}));
  Future<Cart> updateCartItem(int itemId, int quantity) async =>
      Cart.fromJson(await _api.put('/cart/$itemId', {'quantity': quantity}));
  Future<Cart> removeCartItem(int itemId) async => Cart.fromJson(await _api.delete('/cart/$itemId'));
  Future<Cart> clearCart() async => Cart.fromJson(await _api.delete('/cart'));

  // ---------- Đơn hàng ----------
  Future<Order> checkout({
    required String receiverName,
    required String phone,
    required String address,
    String? note,
    required String paymentMethod,
    int? groupId,
  }) async =>
      Order.fromJson(await _api.post('/orders/checkout', {
        'receiverName': receiverName,
        'phone': phone,
        'address': address,
        'note': note,
        'paymentMethod': paymentMethod,
        'groupId': groupId,
      }));

  Future<Paged<Order>> myOrders({String? search, String? status, int page = 1, int pageSize = 10}) async =>
      Paged.fromJson(await _api.get('/orders', query: {'search': search, 'status': status, 'page': page, 'pageSize': pageSize}), Order.fromJson);

  Future<Order> order(int id) async => Order.fromJson(await _api.get('/orders/$id'));
  Future<Order> cancel(int id) async => Order.fromJson(await _api.post('/orders/$id/cancel'));

  // ---------- Thanh toán online ----------
  Future<PaymentInfo> paymentInfo(int id) async => PaymentInfo.fromJson(await _api.get('/orders/$id/payment'));
  Future<Order> simulatePayment(int id) async => Order.fromJson(await _api.post('/orders/$id/simulate-payment'));
}
