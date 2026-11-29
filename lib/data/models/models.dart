/// Các model dữ liệu (map 1-1 với JSON do backend trả về).
library;

double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;
DateTime _dt(dynamic v) => v == null ? DateTime.now() : DateTime.parse(v as String).toLocal();

/// Kết quả có phân trang.
class Paged<T> {
  final List<T> items;
  final int page;
  final int pageSize;
  final int totalItems;
  final int totalPages;

  Paged({required this.items, required this.page, required this.pageSize, required this.totalItems, required this.totalPages});

  factory Paged.fromJson(Map<String, dynamic> j, T Function(Map<String, dynamic>) f) => Paged(
        items: (j['items'] as List).map((e) => f(e as Map<String, dynamic>)).toList(),
        page: j['page'],
        pageSize: j['pageSize'],
        totalItems: j['totalItems'],
        totalPages: j['totalPages'],
      );
}

// ======================= Người dùng =======================
class AppUser {
  final int id;
  final String fullName;
  final String email;
  final String? phone;
  final String? address;
  final String? avatarUrl;
  final String role;
  final bool isEmailVerified;
  final bool isLocked;
  final String provider;
  final bool hasPassword;
  final DateTime createdAt;

  AppUser({
    required this.id,
    required this.fullName,
    required this.email,
    this.phone,
    this.address,
    this.avatarUrl,
    required this.role,
    required this.isEmailVerified,
    required this.isLocked,
    required this.provider,
    required this.hasPassword,
    required this.createdAt,
  });

  bool get isAdmin => role == 'Admin';
  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    return parts.length == 1 ? parts.first[0].toUpperCase() : (parts.first[0] + parts.last[0]).toUpperCase();
  }

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'],
        fullName: j['fullName'] ?? '',
        email: j['email'] ?? '',
        phone: j['phone'],
        address: j['address'],
        avatarUrl: j['avatarUrl'],
        role: j['role'] ?? 'Member',
        isEmailVerified: j['isEmailVerified'] ?? false,
        isLocked: j['isLocked'] ?? false,
        provider: j['provider'] ?? 'local',
        hasPassword: j['hasPassword'] ?? true,
        createdAt: _dt(j['createdAt']),
      );
}

// ======================= Danh mục & sản phẩm =======================
class Category {
  final int id;
  final String name;
  final String? description;
  final String? imageUrl;
  final int productCount;

  Category({required this.id, required this.name, this.description, this.imageUrl, this.productCount = 0});

  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'],
        name: j['name'],
        description: j['description'],
        imageUrl: j['imageUrl'],
        productCount: j['productCount'] ?? 0,
      );
}

class Product {
  final int id;
  final String name;
  final String? description;
  final double price;
  final int stock;
  final String unit;
  final String? imageUrl;
  final int categoryId;
  final String categoryName;
  final DateTime createdAt;

  Product({
    required this.id,
    required this.name,
    this.description,
    required this.price,
    required this.stock,
    required this.unit,
    this.imageUrl,
    required this.categoryId,
    required this.categoryName,
    required this.createdAt,
  });

  bool get inStock => stock > 0;

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: j['id'],
        name: j['name'],
        description: j['description'],
        price: _d(j['price']),
        stock: j['stock'] ?? 0,
        unit: j['unit'] ?? 'cái',
        imageUrl: j['imageUrl'],
        categoryId: j['categoryId'],
        categoryName: j['categoryName'] ?? '',
        createdAt: _dt(j['createdAt']),
      );

  /// Dùng khi lưu sản phẩm vào SQLite (bảng recent_products).
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'price': price,
        'stock': stock,
        'unit': unit,
        'imageUrl': imageUrl,
        'categoryId': categoryId,
        'categoryName': categoryName,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };
}

// ======================= Giỏ hàng =======================
class CartItem {
  final int id;
  final int productId;
  final String productName;
  final String? imageUrl;
  final double price;
  final int quantity;
  final int stock;
  final String unit;
  final double lineTotal;

  CartItem({
    required this.id,
    required this.productId,
    required this.productName,
    this.imageUrl,
    required this.price,
    required this.quantity,
    required this.stock,
    required this.unit,
    required this.lineTotal,
  });

  factory CartItem.fromJson(Map<String, dynamic> j) => CartItem(
        id: j['id'],
        productId: j['productId'],
        productName: j['productName'],
        imageUrl: j['imageUrl'],
        price: _d(j['price']),
        quantity: j['quantity'],
        stock: j['stock'],
        unit: j['unit'] ?? '',
        lineTotal: _d(j['lineTotal']),
      );
}

class Cart {
  final List<CartItem> items;
  final int totalQuantity;
  final double totalAmount;

  const Cart({this.items = const [], this.totalQuantity = 0, this.totalAmount = 0});

  factory Cart.fromJson(Map<String, dynamic> j) => Cart(
        items: (j['items'] as List).map((e) => CartItem.fromJson(e)).toList(),
        totalQuantity: j['totalQuantity'] ?? 0,
        totalAmount: _d(j['totalAmount']),
      );
}

// ======================= Đơn hàng =======================
class OrderItem {
  final int id;
  final int productId;
  final String productName;
  final String? productImage;
  final double unitPrice;
  final int quantity;
  final double lineTotal;

  OrderItem({
    required this.id,
    required this.productId,
    required this.productName,
    this.productImage,
    required this.unitPrice,
    required this.quantity,
    required this.lineTotal,
  });

  factory OrderItem.fromJson(Map<String, dynamic> j) => OrderItem(
        id: j['id'],
        productId: j['productId'],
        productName: j['productName'],
        productImage: j['productImage'],
        unitPrice: _d(j['unitPrice']),
        quantity: j['quantity'],
        lineTotal: _d(j['lineTotal']),
      );
}

class Order {
  final int id;
  final String code;
  final int userId;
  final String userName;
  final String userEmail;
  final int? groupId;
  final String? groupName;
  final String receiverName;
  final String phone;
  final String address;
  final String? note;
  final double totalAmount;
  final String paymentMethod;
  final bool isPaid;
  final DateTime? paidAt;
  final String status;
  final DateTime createdAt;
  final int itemCount;
  final List<OrderItem> items;

  Order({
    required this.id,
    required this.code,
    required this.userId,
    required this.userName,
    required this.userEmail,
    this.groupId,
    this.groupName,
    required this.receiverName,
    required this.phone,
    required this.address,
    this.note,
    required this.totalAmount,
    required this.paymentMethod,
    required this.isPaid,
    this.paidAt,
    required this.status,
    required this.createdAt,
    required this.itemCount,
    required this.items,
  });

  bool get canPayOnline => !isPaid && paymentMethod != 'COD' && status != 'Cancelled';

  factory Order.fromJson(Map<String, dynamic> j) => Order(
        id: j['id'],
        code: j['code'],
        userId: j['userId'],
        userName: j['userName'] ?? '',
        userEmail: j['userEmail'] ?? '',
        groupId: j['groupId'],
        groupName: j['groupName'],
        receiverName: j['receiverName'] ?? '',
        phone: j['phone'] ?? '',
        address: j['address'] ?? '',
        note: j['note'],
        totalAmount: _d(j['totalAmount']),
        paymentMethod: j['paymentMethod'] ?? 'COD',
        isPaid: j['isPaid'] ?? false,
        paidAt: j['paidAt'] == null ? null : _dt(j['paidAt']),
        status: j['status'],
        createdAt: _dt(j['createdAt']),
        itemCount: j['itemCount'] ?? 0,
        items: ((j['items'] as List?) ?? []).map((e) => OrderItem.fromJson(e)).toList(),
      );
}

class PaymentInfo {
  final String method;
  final String qrData;
  final double amount;
  final String content;
  final String provider;
  final String? bankName;
  final String? accountNo;
  final String? accountName;

  PaymentInfo({
    required this.method,
    required this.qrData,
    required this.amount,
    required this.content,
    required this.provider,
    this.bankName,
    this.accountNo,
    this.accountName,
  });

  factory PaymentInfo.fromJson(Map<String, dynamic> j) => PaymentInfo(
        method: j['method'],
        qrData: j['qrData'],
        amount: _d(j['amount']),
        content: j['content'],
        provider: j['provider'],
        bankName: j['bankName'],
        accountNo: j['accountNo'],
        accountName: j['accountName'],
      );
}

// ======================= Nhóm chi tiêu =======================
class GroupSummary {
  final int id;
  final String name;
  final String? description;
  final String inviteCode;
  final double monthlyBudget;
  final String ownerName;
  final int memberCount;
  final double spentThisMonth;
  final bool isOwner;

  GroupSummary({
    required this.id,
    required this.name,
    this.description,
    required this.inviteCode,
    required this.monthlyBudget,
    required this.ownerName,
    required this.memberCount,
    required this.spentThisMonth,
    required this.isOwner,
  });

  factory GroupSummary.fromJson(Map<String, dynamic> j) => GroupSummary(
        id: j['id'],
        name: j['name'],
        description: j['description'],
        inviteCode: j['inviteCode'],
        monthlyBudget: _d(j['monthlyBudget']),
        ownerName: j['ownerName'] ?? '',
        memberCount: j['memberCount'] ?? 0,
        spentThisMonth: _d(j['spentThisMonth']),
        isOwner: j['isOwner'] ?? false,
      );
}

class GroupMemberStat {
  final int userId;
  final String name;
  final String email;
  final bool isOwner;
  final double paid;
  final int orderCount;
  final double balance;

  GroupMemberStat({
    required this.userId,
    required this.name,
    required this.email,
    required this.isOwner,
    required this.paid,
    required this.orderCount,
    required this.balance,
  });

  factory GroupMemberStat.fromJson(Map<String, dynamic> j) => GroupMemberStat(
        userId: j['userId'],
        name: j['name'],
        email: j['email'],
        isOwner: j['isOwner'] ?? false,
        paid: _d(j['paid']),
        orderCount: j['orderCount'] ?? 0,
        balance: _d(j['balance']),
      );
}

class GroupDetail {
  final int id;
  final String name;
  final String? description;
  final String inviteCode;
  final double monthlyBudget;
  final int ownerId;
  final String ownerName;
  final bool isOwner;
  final int month;
  final int year;
  final double totalSpent;
  final double sharePerMember;
  final List<GroupMemberStat> members;
  final List<MapEntry<String, double>> byCategory;
  final List<Order> orders;
  /// Tổng chi 6 tháng gần nhất (tính đến tháng đang xem), dùng cho biểu đồ cột.
  final List<({int year, int month, double total})> monthly;

  GroupDetail({
    required this.id,
    required this.name,
    this.description,
    required this.inviteCode,
    required this.monthlyBudget,
    required this.ownerId,
    required this.ownerName,
    required this.isOwner,
    required this.month,
    required this.year,
    required this.totalSpent,
    required this.sharePerMember,
    required this.members,
    required this.byCategory,
    required this.orders,
    this.monthly = const [],
  });

  factory GroupDetail.fromJson(Map<String, dynamic> j) => GroupDetail(
        id: j['id'],
        name: j['name'],
        description: j['description'],
        inviteCode: j['inviteCode'],
        monthlyBudget: _d(j['monthlyBudget']),
        ownerId: j['ownerId'],
        ownerName: j['ownerName'] ?? '',
        isOwner: j['isOwner'] ?? false,
        month: j['month'],
        year: j['year'],
        totalSpent: _d(j['totalSpent']),
        sharePerMember: _d(j['sharePerMember']),
        members: (j['members'] as List).map((e) => GroupMemberStat.fromJson(e)).toList(),
        byCategory: (j['byCategory'] as List).map((e) => MapEntry(e['category'] as String, _d(e['amount']))).toList(),
        orders: (j['orders'] as List).map((e) => Order.fromJson(e)).toList(),
        monthly: ((j['monthly'] as List?) ?? [])
            .map((e) => (year: e['year'] as int, month: e['month'] as int, total: _d(e['total'])))
            .toList(),
      );
}

// ======================= Thống kê admin =======================
class AdminStats {
  final int users, categories, products, orders, pendingOrders, lowStock;
  final double revenue;
  final Map<String, int> byStatus;
  final List<({DateTime date, double revenue, int orders})> last7Days;

  AdminStats({
    required this.users,
    required this.categories,
    required this.products,
    required this.orders,
    required this.pendingOrders,
    required this.lowStock,
    required this.revenue,
    required this.byStatus,
    required this.last7Days,
  });

  factory AdminStats.fromJson(Map<String, dynamic> j) => AdminStats(
        users: j['users'],
        categories: j['categories'],
        products: j['products'],
        orders: j['orders'],
        pendingOrders: j['pendingOrders'],
        lowStock: j['lowStock'],
        revenue: _d(j['revenue']),
        byStatus: {for (final s in j['byStatus'] as List) s['status'] as String: s['count'] as int},
        last7Days: (j['last7Days'] as List)
            .map((e) => (date: _dt(e['date']), revenue: _d(e['revenue']), orders: e['orders'] as int))
            .toList(),
      );
}
