namespace QLChiTieuNhom.Api.Models;

public static class OrderStatus
{
    public const string Pending = "Pending";       // Chờ xác nhận
    public const string Confirmed = "Confirmed";   // Đã xác nhận
    public const string Shipping = "Shipping";     // Đang giao
    public const string Completed = "Completed";   // Hoàn thành
    public const string Cancelled = "Cancelled";   // Đã hủy
    public const string Returned = "Returned";     // Đã trả hàng (sau khi hoàn thành, admin duyệt trả)
    public static readonly string[] All = [Pending, Confirmed, Shipping, Completed, Cancelled, Returned];
}

/// <summary>Yêu cầu trả hàng: Requested (chờ duyệt) / Approved (đã duyệt) / Rejected (từ chối).</summary>
public static class ReturnStatus
{
    public const string Requested = "Requested";
    public const string Approved = "Approved";
    public const string Rejected = "Rejected";
}

/// <summary>Hoàn tiền: Pending (chờ admin chuyển trả) / Refunded (đã hoàn).</summary>
public static class RefundStatus
{
    public const string Pending = "Pending";
    public const string Refunded = "Refunded";
}

public static class PaymentMethods
{
    public const string Cod = "COD";
    public const string VietQr = "VIETQR";
    public const string VnPay = "VNPAY";
    /// <summary>Trừ tiền từ quỹ chung của nhóm.</summary>
    public const string Fund = "FUND";
    public static readonly string[] All = [Cod, VietQr, VnPay, Fund];
}

/// <summary>Bảng Orders: đơn hàng. Nếu có GroupId thì đơn được tính vào chi tiêu của nhóm.</summary>
public class Order
{
    /// <summary>Tên nhóm khi nhóm của đơn đã bị xóa (GroupId về null). Đơn này không tính vào chi tiêu cá nhân.</summary>
    public string? FormerGroupName { get; set; }

    public int Id { get; set; }
    public string Code { get; set; } = "";
    public int UserId { get; set; }
    public User? User { get; set; }
    public int? GroupId { get; set; }
    public Group? Group { get; set; }

    public string ReceiverName { get; set; } = "";
    public string Phone { get; set; } = "";
    public string Address { get; set; } = "";
    public string? Note { get; set; }

    public decimal TotalAmount { get; set; }
    public string PaymentMethod { get; set; } = PaymentMethods.Cod;
    public bool IsPaid { get; set; }
    public DateTime? PaidAt { get; set; }
    public string Status { get; set; } = OrderStatus.Pending;
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    public DateTime? UpdatedAt { get; set; }

    // ===== Hủy đơn =====
    public string? CancelReason { get; set; }
    /// <summary>Customer / Admin</summary>
    public string? CancelledBy { get; set; }

    // ===== Trả hàng (sau khi đã nhận hàng) =====
    public DateTime? CompletedAt { get; set; }
    public string? ReturnStatus { get; set; }
    public string? ReturnReason { get; set; }
    /// <summary>Đường dẫn ảnh minh chứng, ngăn cách bằng dấu ;</summary>
    public string? ReturnImages { get; set; }
    public DateTime? ReturnRequestedAt { get; set; }
    /// <summary>Phản hồi của admin khi duyệt / từ chối.</summary>
    public string? ReturnNote { get; set; }

    // ===== Hoàn tiền (đơn đã thanh toán mà bị hủy / trả hàng) =====
    public string? RefundStatus { get; set; }
    public decimal? RefundAmount { get; set; }
    public DateTime? RefundedAt { get; set; }

    public ICollection<OrderItem> Items { get; set; } = [];
}

/// <summary>Bảng OrderItems: chi tiết đơn hàng (lưu lại tên/giá tại thời điểm mua).</summary>
public class OrderItem
{
    public int Id { get; set; }
    public int OrderId { get; set; }
    public Order? Order { get; set; }
    public int ProductId { get; set; }
    public Product? Product { get; set; }
    public string ProductName { get; set; } = "";
    public string? ProductImage { get; set; }
    public decimal UnitPrice { get; set; }
    public int Quantity { get; set; }
}
