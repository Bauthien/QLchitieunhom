namespace QLChiTieuNhom.Api.Models;

public static class OrderStatus
{
    public const string Pending = "Pending";       // Chờ xác nhận
    public const string Confirmed = "Confirmed";   // Đã xác nhận
    public const string Shipping = "Shipping";     // Đang giao
    public const string Completed = "Completed";   // Hoàn thành
    public const string Cancelled = "Cancelled";   // Đã hủy
    public static readonly string[] All = [Pending, Confirmed, Shipping, Completed, Cancelled];
}

public static class PaymentMethods
{
    public const string Cod = "COD";
    public const string VietQr = "VIETQR";
    public const string VnPay = "VNPAY";
    public static readonly string[] All = [Cod, VietQr, VnPay];
}

/// <summary>Bảng Orders: đơn hàng. Nếu có GroupId thì đơn được tính vào chi tiêu của nhóm.</summary>
public class Order
{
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
