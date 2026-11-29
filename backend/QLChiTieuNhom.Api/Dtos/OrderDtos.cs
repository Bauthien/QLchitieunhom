using System.ComponentModel.DataAnnotations;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Dtos;

// ===== Giỏ hàng =====
public record AddToCartRequest(int ProductId, int Quantity = 1);
public record UpdateCartRequest(int Quantity);
public record CartItemDto(int Id, int ProductId, string ProductName, string? ImageUrl, decimal Price, int Quantity, int Stock, string Unit, decimal LineTotal);
public record CartDto(List<CartItemDto> Items, int TotalQuantity, decimal TotalAmount);

// ===== Đơn hàng =====
public record CheckoutRequest(
    [Required(ErrorMessage = "Vui lòng nhập tên người nhận")] string ReceiverName,
    [Required(ErrorMessage = "Vui lòng nhập số điện thoại")] string Phone,
    [Required(ErrorMessage = "Vui lòng nhập địa chỉ")] string Address,
    string? Note,
    string PaymentMethod = PaymentMethods.Cod,
    int? GroupId = null);

public record UpdateOrderStatusRequest([Required] string Status);

public record OrderItemDto(int Id, int ProductId, string ProductName, string? ProductImage, decimal UnitPrice, int Quantity, decimal LineTotal);

public record OrderDto(int Id, string Code, int UserId, string UserName, string UserEmail, int? GroupId, string? GroupName,
    string ReceiverName, string Phone, string Address, string? Note, decimal TotalAmount, string PaymentMethod,
    bool IsPaid, DateTime? PaidAt, string Status, DateTime CreatedAt, int ItemCount, List<OrderItemDto> Items)
{
    public static OrderDto From(Order o, bool withItems = true) => new(o.Id, o.Code, o.UserId, o.User?.FullName ?? "", o.User?.Email ?? "",
        o.GroupId, o.Group?.Name, o.ReceiverName, o.Phone, o.Address, o.Note, o.TotalAmount, o.PaymentMethod,
        o.IsPaid, o.PaidAt, o.Status, o.CreatedAt, o.Items.Sum(i => i.Quantity),
        withItems ? o.Items.Select(i => new OrderItemDto(i.Id, i.ProductId, i.ProductName, i.ProductImage, i.UnitPrice, i.Quantity, i.UnitPrice * i.Quantity)).ToList() : []);
}

// ===== Nhóm chi tiêu =====
public record CreateGroupRequest([Required(ErrorMessage = "Vui lòng nhập tên nhóm")] string Name, string? Description, decimal MonthlyBudget);
public record UpdateGroupRequest([Required(ErrorMessage = "Vui lòng nhập tên nhóm")] string Name, string? Description, decimal MonthlyBudget);
public record JoinGroupRequest([Required] string InviteCode);
