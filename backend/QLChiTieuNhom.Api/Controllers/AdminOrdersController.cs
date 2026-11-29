using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Dtos;
using QLChiTieuNhom.Api.Models;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>[ADMIN] Quản lý đơn hàng: danh sách, tìm kiếm, lọc, cập nhật trạng thái, duyệt trả hàng, xác nhận hoàn tiền.</summary>
[ApiController]
[Route("api/admin/orders")]
[Authorize(Roles = Roles.Admin)]
public class AdminOrdersController(AppDbContext db, RealtimeNotifier realtime, NotificationService notify) : ControllerBase
{
    // Luồng trạng thái hợp lệ. Admin chỉ hủy được đơn đang chờ xác nhận;
    // đơn đã xác nhận thì khách tự hủy (có lý do), đơn đang giao không hủy được.
    private static readonly Dictionary<string, string[]> Transitions = new()
    {
        [OrderStatus.Pending] = [OrderStatus.Confirmed, OrderStatus.Cancelled],
        [OrderStatus.Confirmed] = [OrderStatus.Shipping],
        [OrderStatus.Shipping] = [OrderStatus.Completed],
        [OrderStatus.Completed] = [],
        [OrderStatus.Cancelled] = [],
        [OrderStatus.Returned] = [],
    };

    /// <param name="status">Trạng thái đơn, hoặc "ReturnRequested" (chờ duyệt trả hàng), "RefundPending" (chờ hoàn tiền)</param>
    /// <param name="from">Lọc từ ngày (yyyy-MM-dd)</param>
    /// <param name="to">Lọc đến ngày (yyyy-MM-dd)</param>
    [HttpGet]
    public async Task<IActionResult> GetAll(string? search, string? status, DateTime? from, DateTime? to, int page = 1, int pageSize = 10)
    {
        var q = db.Orders.Include(o => o.User).Include(o => o.Group).Include(o => o.Items).AsQueryable();
        if (status == "ReturnRequested") q = q.Where(o => o.ReturnStatus == ReturnStatus.Requested);
        else if (status == "RefundPending") q = q.Where(o => o.RefundStatus == RefundStatus.Pending);
        else if (status == "ReturnRejected") q = q.Where(o => o.ReturnStatus == ReturnStatus.Rejected);
        else if (!string.IsNullOrWhiteSpace(status)) q = q.Where(o => o.Status == status);
        if (from.HasValue) q = q.Where(o => o.CreatedAt >= from.Value.Date);
        if (to.HasValue) q = q.Where(o => o.CreatedAt < to.Value.Date.AddDays(1));
        if (!string.IsNullOrWhiteSpace(search))
        {
            var s = search.Trim();
            q = q.Where(o => o.Code.Contains(s) || o.ReceiverName.Contains(s) || o.Phone.Contains(s) || o.User!.Email.Contains(s));
        }
        var paged = await q.OrderByDescending(o => o.CreatedAt).AsSplitQuery().ToPagedAsync(page, pageSize);
        return Ok(new PagedResult<OrderDto>(paged.Items.Select(o => OrderDto.From(o)).ToList(), paged.Page, paged.PageSize, paged.TotalItems, paged.TotalPages));
    }

    /// <summary>Số việc admin cần xử lý (hiện số trên các nút lọc).</summary>
    [HttpGet("todo")]
    public async Task<IActionResult> Todo() => Ok(new
    {
        pending = await db.Orders.CountAsync(o => o.Status == OrderStatus.Pending),
        returnRequested = await db.Orders.CountAsync(o => o.ReturnStatus == ReturnStatus.Requested),
        refundPending = await db.Orders.CountAsync(o => o.RefundStatus == RefundStatus.Pending),
        returnRejected = await db.Orders.CountAsync(o => o.ReturnStatus == ReturnStatus.Rejected),
    });

    [HttpPut("{id:int}/status")]
    public async Task<IActionResult> UpdateStatus(int id, UpdateOrderStatusRequest req)
    {
        var order = await Load(id);
        if (order == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        if (!Transitions.TryGetValue(order.Status, out var next) || !next.Contains(req.Status))
            return BadRequest(new
            {
                message = req.Status == OrderStatus.Cancelled
                    ? "Admin chỉ hủy được đơn đang chờ xác nhận"
                    : "Không thể chuyển sang trạng thái này",
            });
        if (req.Status == OrderStatus.Cancelled && string.IsNullOrWhiteSpace(req.Reason))
            return BadRequest(new { message = "Vui lòng nhập lý do hủy đơn" });
        if (req.Status == OrderStatus.Confirmed && !order.IsPaid && order.PaymentMethod is PaymentMethods.VietQr or PaymentMethods.VnPay)
            return BadRequest(new { message = "Đơn chuyển khoản chưa được thanh toán, chưa xác nhận được. Chờ khách chuyển khoản hoặc hủy đơn" });

        await using var tx = await db.Database.BeginTransactionAsync();
        if (!await OrderMoney.ClaimStatusAsync(db, order.Id, order.Status, req.Status))
            return BadRequest(new { message = "Đơn hàng vừa được xử lý, vui lòng tải lại" });
        if (req.Status == OrderStatus.Cancelled)
        {
            await OrdersController.RestoreStockAsync(db, order);
            await OrderMoney.RefundIfPaidAsync(db, order);
            order.CancelReason = req.Reason!.Trim();
            order.CancelledBy = "Admin";
        }
        if (req.Status == OrderStatus.Completed)
        {
            order.CompletedAt = DateTime.Now;
            if (!order.IsPaid && order.PaymentMethod == PaymentMethods.Cod)
            {
                order.IsPaid = true; // COD: giao xong là đã thu tiền
                order.PaidAt = DateTime.Now;
            }
        }
        order.Status = req.Status;
        order.UpdatedAt = DateTime.Now;
        await db.SaveChangesAsync();
        await tx.CommitAsync();
        await realtime.OrderChanged(order, req.Status == OrderStatus.Cancelled ? "cancelled" : "status");
        var label = req.Status switch
        {
            OrderStatus.Confirmed => "đã được xác nhận", OrderStatus.Shipping => "đang được giao",
            OrderStatus.Completed => "đã giao thành công", _ => "đã bị shop hủy",
        };
        await notify.NotifyAsync(order.UserId, "order", $"Đơn {order.Code} {label}",
            req.Status == OrderStatus.Cancelled ? $"Lý do: {order.CancelReason}" : null, $"order:{order.Id}");
        return Ok(OrderDto.From(order));
    }

    /// <summary>Duyệt / từ chối yêu cầu trả hàng. Duyệt: nhập lại kho, đơn thành "Đã trả hàng", tạo khoản hoàn tiền.</summary>
    [HttpPut("{id:int}/return")]
    public async Task<IActionResult> ReviewReturn(int id, ReviewReturnRequest req)
    {
        var order = await Load(id);
        if (order == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        if (order.ReturnStatus != ReturnStatus.Requested) return BadRequest(new { message = "Đơn hàng không có yêu cầu trả hàng đang chờ duyệt" });
        if (!req.Approve && string.IsNullOrWhiteSpace(req.Note)) return BadRequest(new { message = "Vui lòng nhập lý do từ chối" });

        await using var tx = await db.Database.BeginTransactionAsync();
        // Duyệt / từ chối chỉ một lần (bấm 2 lần không hoàn tiền, hoàn kho 2 lần)
        var newReturn = req.Approve ? ReturnStatus.Approved : ReturnStatus.Rejected;
        if (await db.Orders.Where(o => o.Id == id && o.ReturnStatus == ReturnStatus.Requested)
                .ExecuteUpdateAsync(s => s.SetProperty(o => o.ReturnStatus, newReturn)) == 0)
            return BadRequest(new { message = "Yêu cầu trả hàng vừa được xử lý, vui lòng tải lại" });
        order.ReturnNote = string.IsNullOrWhiteSpace(req.Note) ? null : req.Note.Trim();
        if (req.Approve)
        {
            await OrdersController.RestoreStockAsync(db, order);
            await OrderMoney.RefundIfPaidAsync(db, order);
            order.ReturnStatus = ReturnStatus.Approved;
            order.Status = OrderStatus.Returned;
        }
        else
        {
            order.ReturnStatus = ReturnStatus.Rejected;
        }
        order.UpdatedAt = DateTime.Now;
        await db.SaveChangesAsync();
        await tx.CommitAsync();
        await realtime.OrderChanged(order, req.Approve ? "return-approved" : "return-rejected");
        await notify.NotifyAsync(order.UserId, "order",
            req.Approve ? $"Shop đã chấp nhận trả hàng đơn {order.Code}" : $"Shop từ chối trả hàng đơn {order.Code}",
            order.ReturnNote, $"order:{order.Id}");
        return Ok(OrderDto.From(order));
    }

    /// <summary>Admin đã chuyển trả tiền cho khách (đơn VietQR / VNPay / COD đã thu) thì bấm xác nhận.</summary>
    [HttpPost("{id:int}/refund")]
    public async Task<IActionResult> ConfirmRefund(int id)
    {
        var order = await Load(id);
        if (order == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        if (order.RefundStatus != RefundStatus.Pending) return BadRequest(new { message = "Đơn hàng không có khoản chờ hoàn tiền" });
        if (await db.Orders.Where(o => o.Id == id && o.RefundStatus == RefundStatus.Pending)
                .ExecuteUpdateAsync(s => s.SetProperty(o => o.RefundStatus, RefundStatus.Refunded)) == 0)
            return BadRequest(new { message = "Đơn hàng vừa được xác nhận hoàn tiền" });
        order.RefundStatus = RefundStatus.Refunded;
        order.RefundedAt = DateTime.Now;
        order.UpdatedAt = DateTime.Now;
        await db.SaveChangesAsync();
        await realtime.OrderChanged(order, "refunded");
        await notify.NotifyAsync(order.UserId, "order", $"Shop đã hoàn {OrderMoney.Money(order.RefundAmount ?? order.TotalAmount)} cho đơn {order.Code}", null, $"order:{order.Id}");
        return Ok(OrderDto.From(order));
    }

    private Task<Order?> Load(int id) => db.Orders.Include(o => o.Items).Include(o => o.User).Include(o => o.Group)
        .AsSplitQuery().FirstOrDefaultAsync(o => o.Id == id);
}
