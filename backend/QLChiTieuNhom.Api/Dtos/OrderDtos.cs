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

/// <summary>Reason bắt buộc khi chuyển sang Cancelled.</summary>
public record UpdateOrderStatusRequest([Required] string Status, string? Reason = null);
public record CancelOrderRequest(string? Reason);
/// <summary>Admin duyệt (Approve = true) hoặc từ chối yêu cầu trả hàng, Note là phản hồi cho khách.</summary>
public record ReviewReturnRequest(bool Approve, string? Note);

public record OrderItemDto(int Id, int ProductId, string ProductName, string? ProductImage, decimal UnitPrice, int Quantity, decimal LineTotal);

public record OrderDto(int Id, string Code, int UserId, string UserName, string UserEmail, int? GroupId, string? GroupName,
    string ReceiverName, string Phone, string Address, string? Note, decimal TotalAmount, string PaymentMethod,
    bool IsPaid, DateTime? PaidAt, string Status, DateTime CreatedAt, int ItemCount, List<OrderItemDto> Items,
    DateTime? UpdatedAt, string? CancelReason, string? CancelledBy,
    DateTime? CompletedAt, DateTime? ReturnDeadline, string? ReturnStatus, string? ReturnReason, List<string> ReturnImages,
    DateTime? ReturnRequestedAt, string? ReturnNote,
    string? RefundStatus, decimal? RefundAmount, DateTime? RefundedAt)
{
    /// <summary>Số ngày được yêu cầu trả hàng kể từ khi đơn hoàn thành.</summary>
    public const int ReturnDays = 7;

    public static OrderDto From(Order o, bool withItems = true) => new(o.Id, o.Code, o.UserId, o.User?.FullName ?? "", o.User?.Email ?? "",
        o.GroupId, o.Group?.Name ?? (o.FormerGroupName != null ? $"{o.FormerGroupName} (nhóm đã xóa)" : null), o.ReceiverName, o.Phone, o.Address, o.Note, o.TotalAmount, o.PaymentMethod,
        o.IsPaid, o.PaidAt, o.Status, o.CreatedAt, o.Items.Sum(i => i.Quantity),
        withItems ? o.Items.Select(i => new OrderItemDto(i.Id, i.ProductId, i.ProductName, i.ProductImage, i.UnitPrice, i.Quantity, i.UnitPrice * i.Quantity)).ToList() : [],
        o.UpdatedAt, o.CancelReason, o.CancelledBy,
        o.CompletedAt, (o.CompletedAt ?? (o.Status == OrderStatus.Completed ? o.UpdatedAt : null))?.AddDays(ReturnDays),
        o.ReturnStatus, o.ReturnReason,
        string.IsNullOrEmpty(o.ReturnImages) ? [] : o.ReturnImages.Split(';', StringSplitOptions.RemoveEmptyEntries).ToList(),
        o.ReturnRequestedAt, o.ReturnNote, o.RefundStatus, o.RefundAmount, o.RefundedAt);
}

// ===== Nhóm chi tiêu =====
public record CreateGroupRequest([Required(ErrorMessage = "Vui lòng nhập tên nhóm")] string Name, string? Description, decimal MonthlyBudget,
    decimal WeeklyBudget = 0, DateTime? StartDate = null, DateTime? EndDate = null);
public record UpdateGroupRequest([Required(ErrorMessage = "Vui lòng nhập tên nhóm")] string Name, string? Description, decimal MonthlyBudget,
    decimal WeeklyBudget = 0, DateTime? StartDate = null, DateTime? EndDate = null);
public record CategoryBudgetItem(string Category, decimal MonthlyLimit);
public record SetCoAdminRequest(bool IsCoAdmin);
public record JoinGroupRequest([Required] string InviteCode);
/// <summary>Thêm bạn bè thẳng vào nhóm (không cần mã mời).</summary>
public record AddMembersRequest(List<int> UserIds);

// ===== Quỹ nhóm =====
public record FundTopUpRequest(decimal Amount);
