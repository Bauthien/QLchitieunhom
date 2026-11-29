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

  /// Ảnh trước lần đổi gần nhất (chỉ admin dùng để quay lại).
  final String? previousImageUrl;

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
    this.previousImageUrl,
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
        previousImageUrl: j['previousImageUrl'],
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
  // Hủy đơn
  final String? cancelReason;
  final String? cancelledBy; // Customer / Admin
  // Trả hàng (sau khi nhận hàng)
  final DateTime? completedAt;
  final DateTime? returnDeadline;
  final String? returnStatus; // Requested / Approved / Rejected
  final String? returnReason;
  final List<String> returnImages;
  final DateTime? returnRequestedAt;
  final String? returnNote;
  // Hoàn tiền
  final String? refundStatus; // Pending / Refunded
  final double? refundAmount;
  final DateTime? refundedAt;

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
    this.cancelReason,
    this.cancelledBy,
    this.completedAt,
    this.returnDeadline,
    this.returnStatus,
    this.returnReason,
    this.returnImages = const [],
    this.returnRequestedAt,
    this.returnNote,
    this.refundStatus,
    this.refundAmount,
    this.refundedAt,
  });

  bool get canPayOnline => !isPaid && (paymentMethod == 'VIETQR' || paymentMethod == 'VNPAY') && status != 'Cancelled';

  /// Khách được hủy khi đơn chưa giao (chờ xác nhận / đã xác nhận).
  bool get canCustomerCancel => status == 'Pending' || status == 'Confirmed';

  /// Khách được yêu cầu trả hàng: đã nhận hàng, chưa gửi yêu cầu, còn trong hạn.
  bool get canRequestReturn =>
      status == 'Completed' && returnStatus == null && returnDeadline != null && DateTime.now().isBefore(returnDeadline!);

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
        cancelReason: j['cancelReason'],
        cancelledBy: j['cancelledBy'],
        completedAt: j['completedAt'] == null ? null : _dt(j['completedAt']),
        returnDeadline: j['returnDeadline'] == null ? null : _dt(j['returnDeadline']),
        returnStatus: j['returnStatus'],
        returnReason: j['returnReason'],
        returnImages: ((j['returnImages'] as List?) ?? []).cast<String>(),
        returnRequestedAt: j['returnRequestedAt'] == null ? null : _dt(j['returnRequestedAt']),
        returnNote: j['returnNote'],
        refundStatus: j['refundStatus'],
        refundAmount: j['refundAmount'] == null ? null : _d(j['refundAmount']),
        refundedAt: j['refundedAt'] == null ? null : _dt(j['refundedAt']),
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
  final double fundBalance;
  final bool isOwner;
  final String? avatarUrl;
  final DateTime? startDate;
  final DateTime? endDate;

  GroupSummary({
    required this.id,
    required this.name,
    this.description,
    required this.inviteCode,
    required this.monthlyBudget,
    required this.ownerName,
    required this.memberCount,
    required this.spentThisMonth,
    this.fundBalance = 0,
    required this.isOwner,
    this.avatarUrl,
    this.startDate,
    this.endDate,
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
        fundBalance: _d(j['fundBalance']),
        isOwner: j['isOwner'] ?? false,
        avatarUrl: j['avatarUrl'],
        startDate: j['startDate'] == null ? null : _dt(j['startDate']),
        endDate: j['endDate'] == null ? null : _dt(j['endDate']),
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
  final bool isCoAdmin;
  final String? avatarUrl;
  final DateTime? joinedAt;

  /// Tiền mình góp quỹ đã được dùng để trả đơn trong tháng (tính như mình trả hộ).
  final double fundUsed;

  /// Công nợ hiện tại (từ trước đến nay, đã trừ các lần trả nợ): > 0 được nhận lại, < 0 còn nợ, 0 đã xong.
  final double debtNet;

  /// Tiền thu (bán ve chai...) người này đang giữ trong tháng, phải chia lại cho mọi người.
  final double incomeHeld;

  /// Chữ cái đầu của tên (ảnh đại diện giữ chỗ).
  String get initials => name.trim().isEmpty ? '?' : name.trim().split(' ').last[0].toUpperCase();

  GroupMemberStat({
    required this.userId,
    required this.name,
    required this.email,
    required this.isOwner,
    required this.paid,
    required this.orderCount,
    required this.balance,
    this.isCoAdmin = false,
    this.avatarUrl,
    this.joinedAt,
    this.fundUsed = 0,
    this.debtNet = 0,
    this.incomeHeld = 0,
  });

  factory GroupMemberStat.fromJson(Map<String, dynamic> j) => GroupMemberStat(
        userId: j['userId'],
        name: j['name'],
        email: j['email'],
        isOwner: j['isOwner'] ?? false,
        paid: _d(j['paid']),
        orderCount: j['orderCount'] ?? 0,
        balance: _d(j['balance']),
        isCoAdmin: j['isCoAdmin'] ?? false,
        avatarUrl: j['avatarUrl'],
        joinedAt: j['joinedAt'] == null ? null : _dt(j['joinedAt']),
        fundUsed: _d(j['fundUsed']),
        debtNet: _d(j['debtNet']),
        incomeHeld: _d(j['incomeHeld']),
      );
}

class GroupDetail {
  final int id;
  final String name;
  final String? description;
  final String inviteCode;
  final double monthlyBudget;
  final double fundBalance;
  final double weeklyBudget;
  final double weekSpent;
  final double totalIncome;
  final String? avatarUrl;
  final DateTime? startDate;
  final DateTime? endDate;
  /// Trưởng nhóm hoặc phó nhóm: được sửa nhóm, ngân sách, thêm / xóa thành viên.
  final bool canManage;
  final List<({String category, double limit, double spent})> categoryBudgets;
  /// Công nợ của mình trong nhóm (từ trước đến nay): > 0 được nhận lại, < 0 đang nợ.
  final double myNet;
  /// Số khoản trả nợ người khác báo đã trả, đang chờ mình xác nhận.
  final int pendingForMe;
  /// Gợi ý trả nợ có liên quan đến mình (mình trả ai / ai trả mình).
  final List<DebtTransfer> myTransfers;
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
    this.fundBalance = 0,
    this.weeklyBudget = 0,
    this.weekSpent = 0,
    this.totalIncome = 0,
    this.avatarUrl,
    this.startDate,
    this.endDate,
    this.canManage = false,
    this.categoryBudgets = const [],
    this.myNet = 0,
    this.pendingForMe = 0,
    this.myTransfers = const [],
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
        fundBalance: _d(j['fundBalance']),
        weeklyBudget: _d(j['weeklyBudget']),
        weekSpent: _d(j['weekSpent']),
        totalIncome: _d(j['totalIncome']),
        avatarUrl: j['avatarUrl'],
        startDate: j['startDate'] == null ? null : _dt(j['startDate']),
        endDate: j['endDate'] == null ? null : _dt(j['endDate']),
        canManage: j['canManage'] ?? false,
        myNet: _d(j['myNet']),
        pendingForMe: j['pendingForMe'] ?? 0,
        myTransfers: ((j['myTransfers'] as List?) ?? []).map((e) => DebtTransfer.fromJson(e)).toList(),
        categoryBudgets: ((j['categoryBudgets'] as List?) ?? [])
            .map((c) => (category: c['category'] as String, limit: _d(c['monthlyLimit']), spent: _d(c['spent'])))
            .toList(),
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

// ===================== Quỹ nhóm =====================

/// Một dòng thu / chi của quỹ nhóm.
class FundTransaction {
  final int id;
  final String code;
  final String type; // TopUp / Payment / Refund
  final double amount;
  final String status; // Pending / Completed
  final int? orderId;
  final String? note;
  final DateTime createdAt;
  final DateTime? completedAt;
  final int userId;
  final String userName;

  FundTransaction({
    required this.id,
    required this.code,
    required this.type,
    required this.amount,
    required this.status,
    this.orderId,
    this.note,
    required this.createdAt,
    this.completedAt,
    required this.userId,
    required this.userName,
  });

  /// Nạp và hoàn tiền làm tăng quỹ, trả đơn làm giảm quỹ.
  /// Tiền vào quỹ (nạp, hoàn đơn); trả đơn và trả lại quỹ là tiền ra.
  bool get isIncome => type != 'Payment' && type != 'Withdraw';
  bool get isPending => status == 'Pending';

  factory FundTransaction.fromJson(Map<String, dynamic> j) => FundTransaction(
        id: j['id'],
        code: j['code'] ?? '',
        type: j['type'],
        amount: _d(j['amount']),
        status: j['status'],
        orderId: j['orderId'],
        note: j['note'],
        createdAt: _dt(j['createdAt']),
        completedAt: j['completedAt'] == null ? null : _dt(j['completedAt']),
        userId: j['userId'],
        userName: j['userName'] ?? '',
      );
}

class FundMember {
  final int userId;
  final String name;
  final String? avatarUrl;
  final double contributed;
  final double target;
  FundMember({required this.userId, required this.name, this.avatarUrl, required this.contributed, required this.target});

  factory FundMember.fromJson(Map<String, dynamic> j) => FundMember(
        userId: j['userId'],
        name: j['name'] ?? '',
        avatarUrl: j['avatarUrl'],
        contributed: _d(j['contributed']),
        target: _d(j['target']),
      );
}

/// Quỹ nhóm: số dư, mục tiêu góp tháng này (= ngân sách tháng), đóng góp từng người, lịch sử.
class GroupFund {
  final int groupId;
  final String groupName;
  final double balance;
  final double monthlyTarget;
  final double contributedThisMonth;
  final double sharePerMember;
  final List<FundMember> members;
  final Paged<FundTransaction> transactions;
  final int ownerId;

  GroupFund({
    this.ownerId = 0,
    required this.groupId,
    required this.groupName,
    required this.balance,
    required this.monthlyTarget,
    required this.contributedThisMonth,
    required this.sharePerMember,
    required this.members,
    required this.transactions,
  });

  factory GroupFund.fromJson(Map<String, dynamic> j) => GroupFund(
        groupId: j['groupId'],
        groupName: j['groupName'] ?? '',
        ownerId: j['ownerId'] ?? 0,
        balance: _d(j['balance']),
        monthlyTarget: _d(j['monthlyTarget']),
        contributedThisMonth: _d(j['contributedThisMonth']),
        sharePerMember: _d(j['sharePerMember']),
        members: (j['members'] as List).map((e) => FundMember.fromJson(e)).toList(),
        transactions: Paged.fromJson(j['transactions'], FundTransaction.fromJson),
      );
}

// ===================== Bạn bè =====================

/// Thông tin công khai của một người dùng khác (không có số điện thoại, địa chỉ).
class PublicUser {
  final int id;
  final String fullName;
  final String email;
  final String? avatarUrl;
  PublicUser({required this.id, required this.fullName, required this.email, this.avatarUrl});

  /// Chữ cái đầu của tên (hiện trên ảnh đại diện khi chưa có ảnh).
  String get initials => fullName.trim().isEmpty ? '?' : fullName.trim().split(' ').last[0].toUpperCase();

  factory PublicUser.fromJson(Map<String, dynamic> j) =>
      PublicUser(id: j['id'], fullName: j['fullName'] ?? '', email: j['email'] ?? '', avatarUrl: j['avatarUrl']);
}

/// Một dòng bạn bè / lời mời kết bạn.
class FriendEntry {
  final int friendshipId;
  final String status; // Pending / Accepted
  final DateTime createdAt;
  final DateTime? since;
  final PublicUser user;
  FriendEntry({required this.friendshipId, required this.status, required this.createdAt, this.since, required this.user});

  factory FriendEntry.fromJson(Map<String, dynamic> j) => FriendEntry(
        friendshipId: j['friendshipId'],
        status: j['status'],
        createdAt: _dt(j['createdAt']),
        since: j['since'] == null ? null : _dt(j['since']),
        user: PublicUser.fromJson(j['user']),
      );
}

class FriendLists {
  final List<FriendEntry> friends;
  final List<FriendEntry> incoming; // lời mời mình nhận
  final List<FriendEntry> outgoing; // lời mời mình đã gửi
  FriendLists({required this.friends, required this.incoming, required this.outgoing});

  factory FriendLists.fromJson(Map<String, dynamic> j) => FriendLists(
        friends: (j['friends'] as List).map((e) => FriendEntry.fromJson(e)).toList(),
        incoming: (j['incoming'] as List).map((e) => FriendEntry.fromJson(e)).toList(),
        outgoing: (j['outgoing'] as List).map((e) => FriendEntry.fromJson(e)).toList(),
      );
}

/// Kết quả tìm người: kèm quan hệ hiện tại none / friend / incoming / outgoing.
class UserSearchResult {
  final PublicUser user;
  final String relation;
  final int? friendshipId;
  UserSearchResult({required this.user, required this.relation, this.friendshipId});

  factory UserSearchResult.fromJson(Map<String, dynamic> j) =>
      UserSearchResult(user: PublicUser.fromJson(j['user']), relation: j['relation'], friendshipId: j['friendshipId']);
}

// ===================== Thu chi tự ghi, công nợ =====================

class ExpenseShare {
  final int userId;
  final String name;
  final double value;
  final double amount;
  ExpenseShare({required this.userId, required this.name, required this.value, required this.amount});
  factory ExpenseShare.fromJson(Map<String, dynamic> j) =>
      ExpenseShare(userId: j['userId'], name: j['name'] ?? '', value: _d(j['value']), amount: _d(j['amount']));
}

/// Khoản thu / chi nhóm tự ghi.
class GroupExpense {
  final int id;
  final String type; // Expense / Income
  final String title;
  final double amount;
  final String category;
  final int paidById;
  final String paidByName;
  final DateTime date;
  final String splitMode; // Equal / Exact / Percent / Shares
  final String? note;
  final String? receiptUrl;
  final int createdById;
  final List<ExpenseShare> shares;

  GroupExpense({
    required this.id,
    required this.type,
    required this.title,
    required this.amount,
    required this.category,
    required this.paidById,
    required this.paidByName,
    required this.date,
    required this.splitMode,
    this.note,
    this.receiptUrl,
    required this.createdById,
    required this.shares,
  });

  bool get isIncome => type == 'Income';

  factory GroupExpense.fromJson(Map<String, dynamic> j) => GroupExpense(
        id: j['id'],
        type: j['type'],
        title: j['title'] ?? '',
        amount: _d(j['amount']),
        category: j['category'] ?? 'Khác',
        paidById: j['paidById'],
        paidByName: j['paidByName'] ?? '',
        date: _dt(j['date']),
        splitMode: j['splitMode'] ?? 'Equal',
        note: j['note'],
        receiptUrl: j['receiptUrl'],
        createdById: j['createdById'],
        shares: ((j['shares'] as List?) ?? []).map((e) => ExpenseShare.fromJson(e)).toList(),
      );
}

class DebtBalance {
  final int userId;
  final String name;
  final String? avatarUrl;
  final double paid;
  final double owed;
  /// > 0: được nhận lại, < 0: còn nợ.
  final double net;
  /// false: đã rời / bị xóa khỏi nhóm nhưng công nợ cũ vẫn giữ.
  final bool isMember;
  /// Tiền thu đang giữ (phải chia lại) và phần tiền thu được chia.
  final double incomeHeld;
  final double incomeShare;
  /// Đã trả nợ cho người khác / đã nhận trả nợ (đã xác nhận).
  final double settledOut;
  final double settledIn;
  DebtBalance(
      {required this.userId,
      required this.name,
      this.avatarUrl,
      required this.paid,
      required this.owed,
      required this.net,
      this.isMember = true,
      this.incomeHeld = 0,
      this.incomeShare = 0,
      this.settledOut = 0,
      this.settledIn = 0});
  factory DebtBalance.fromJson(Map<String, dynamic> j) => DebtBalance(
      userId: j['userId'],
      name: j['name'] ?? '',
      avatarUrl: j['avatarUrl'],
      paid: _d(j['paid']),
      owed: _d(j['owed']),
      net: _d(j['net']),
      isMember: j['isMember'] ?? true,
      incomeHeld: _d(j['incomeHeld']),
      incomeShare: _d(j['incomeShare']),
      settledOut: _d(j['settledOut']),
      settledIn: _d(j['settledIn']));
}

class DebtTransfer {
  final int fromUserId;
  final String fromName;
  final int toUserId;
  final String toName;
  final double amount;
  DebtTransfer({required this.fromUserId, required this.fromName, required this.toUserId, required this.toName, required this.amount});
  factory DebtTransfer.fromJson(Map<String, dynamic> j) => DebtTransfer(
      fromUserId: j['fromUserId'], fromName: j['fromName'] ?? '', toUserId: j['toUserId'], toName: j['toName'] ?? '', amount: _d(j['amount']));
}

class SettlementItem {
  final int id;
  final int fromUserId;
  final String fromName;
  final int toUserId;
  final String toName;
  final double amount;
  final String? note;
  final String status; // Pending / Confirmed
  final DateTime createdAt;
  SettlementItem({
    required this.id,
    required this.fromUserId,
    required this.fromName,
    required this.toUserId,
    required this.toName,
    required this.amount,
    this.note,
    required this.status,
    required this.createdAt,
  });
  bool get isPending => status == 'Pending';
  factory SettlementItem.fromJson(Map<String, dynamic> j) => SettlementItem(
        id: j['id'],
        fromUserId: j['fromUserId'],
        fromName: j['fromName'] ?? '',
        toUserId: j['toUserId'],
        toName: j['toName'] ?? '',
        amount: _d(j['amount']),
        note: j['note'],
        status: j['status'],
        createdAt: _dt(j['createdAt']),
      );
}

class GroupDebts {
  final List<DebtBalance> balances;
  final List<DebtTransfer> transfers;
  final double myNet;
  final List<SettlementItem> settlements;
  GroupDebts({required this.balances, required this.transfers, required this.myNet, required this.settlements});
  factory GroupDebts.fromJson(Map<String, dynamic> j) => GroupDebts(
        balances: (j['balances'] as List).map((e) => DebtBalance.fromJson(e)).toList(),
        transfers: (j['transfers'] as List).map((e) => DebtTransfer.fromJson(e)).toList(),
        myNet: _d(j['myNet']),
        settlements: (j['settlements'] as List).map((e) => SettlementItem.fromJson(e)).toList(),
      );
}

class GroupActivityItem {
  final int id;
  final String userName;
  final String? avatarUrl;
  final String action;
  final DateTime createdAt;
  GroupActivityItem({required this.id, required this.userName, this.avatarUrl, required this.action, required this.createdAt});
  factory GroupActivityItem.fromJson(Map<String, dynamic> j) => GroupActivityItem(
      id: j['id'], userName: j['userName'] ?? '', avatarUrl: j['avatarUrl'], action: j['action'] ?? '', createdAt: _dt(j['createdAt']));
}

// ===================== Thông báo =====================

class AppNotification {
  final int id;
  final String type;
  final String title;
  final String? body;
  /// "order:12", "group:3", "friends", "friends:requests"
  final String? link;
  final bool isRead;
  final DateTime createdAt;
  AppNotification({required this.id, required this.type, required this.title, this.body, this.link, required this.isRead, required this.createdAt});
  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'],
        type: j['type'] ?? '',
        title: j['title'] ?? '',
        body: j['body'],
        link: j['link'],
        isRead: j['isRead'] ?? false,
        createdAt: _dt(j['createdAt']),
      );
}

// ===================== Ngân sách cá nhân, thống kê =====================

/// Ngân sách cá nhân tháng: hạn mức, đã chi (đơn riêng + phần mình chịu trong các nhóm).
class PersonalBudget {
  final int month;
  final int year;
  final double monthlyLimit;
  final double spent;
  final double personalOrders;
  final double groupShare;
  final List<({int groupId, String groupName, double amount})> byGroup;

  PersonalBudget({
    required this.month,
    required this.year,
    required this.monthlyLimit,
    required this.spent,
    required this.personalOrders,
    required this.groupShare,
    required this.byGroup,
  });

  double get ratio => monthlyLimit > 0 ? spent / monthlyLimit : 0;

  factory PersonalBudget.fromJson(Map<String, dynamic> j) => PersonalBudget(
        month: j['month'],
        year: j['year'],
        monthlyLimit: _d(j['monthlyLimit']),
        spent: _d(j['spent']),
        personalOrders: _d(j['personalOrders']),
        groupShare: _d(j['groupShare']),
        byGroup: ((j['byGroup'] as List?) ?? [])
            .map((g) => (groupId: g['groupId'] as int, groupName: g['groupName'] as String, amount: _d(g['amount'])))
            .toList(),
      );
}

/// Thống kê thu / chi của nhóm theo ngày, tuần, tháng, năm.
class GroupStats {
  final String period;
  final double totalIncome;
  final double totalExpense;
  final List<({String label, DateTime from, double income, double expense})> series;
  final List<MapEntry<String, double>> byCategory;
  final List<({int userId, String name, double paid})> byMember;

  GroupStats({
    required this.period,
    required this.totalIncome,
    required this.totalExpense,
    required this.series,
    required this.byCategory,
    required this.byMember,
  });

  factory GroupStats.fromJson(Map<String, dynamic> j) => GroupStats(
        period: j['period'],
        totalIncome: _d(j['totalIncome']),
        totalExpense: _d(j['totalExpense']),
        series: (j['series'] as List).map((p) => (label: p['label'] as String, from: _dt(p['from']), income: _d(p['income']), expense: _d(p['expense']))).toList(),
        byCategory: (j['byCategory'] as List).map((c) => MapEntry(c['category'] as String, _d(c['amount']))).toList(),
        byMember: (j['byMember'] as List).map((m) => (userId: m['userId'] as int, name: m['name'] as String, paid: _d(m['paid']))).toList(),
      );
}

/// Tóm tắt thu chi tự ghi trong tháng của nhóm, kèm phần của mình.
class ExpenseSummary {
  final int count;
  final double totalExpense;
  final double totalIncome;
  /// Mình đã trả hộ nhóm bao nhiêu (các khoản chi mình là người trả).
  final double myPaid;
  /// Phần mình phải chịu trong các khoản chi.
  final double myShare;
  /// Tiền thu mình đang giữ / phần tiền thu mình được chia.
  final double myIncomeHeld;
  final double myIncomeShare;
  ExpenseSummary(
      {required this.count,
      required this.totalExpense,
      required this.totalIncome,
      required this.myPaid,
      required this.myShare,
      this.myIncomeHeld = 0,
      this.myIncomeShare = 0});
  factory ExpenseSummary.fromJson(Map<String, dynamic> j) => ExpenseSummary(
        count: j['count'] ?? 0,
        totalExpense: _d(j['totalExpense']),
        totalIncome: _d(j['totalIncome']),
        myPaid: _d(j['myPaid']),
        myShare: _d(j['myShare']),
        myIncomeHeld: _d(j['myIncomeHeld']),
        myIncomeShare: _d(j['myIncomeShare']),
      );
}
