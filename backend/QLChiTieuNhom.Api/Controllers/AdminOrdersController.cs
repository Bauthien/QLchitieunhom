using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Dtos;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>[ADMIN] Quản lý đơn hàng: danh sách, tìm kiếm, lọc theo ngày, cập nhật trạng thái.</summary>
[ApiController]
[Route("api/admin/orders")]
[Authorize(Roles = Roles.Admin)]
public class AdminOrdersController(AppDbContext db) : ControllerBase
{
    // Luồng trạng thái hợp lệ
    private static readonly Dictionary<string, string[]> Transitions = new()
    {
        [OrderStatus.Pending] = [OrderStatus.Confirmed, OrderStatus.Cancelled],
        [OrderStatus.Confirmed] = [OrderStatus.Shipping, OrderStatus.Cancelled],
        [OrderStatus.Shipping] = [OrderStatus.Completed, OrderStatus.Cancelled],
        [OrderStatus.Completed] = [],
        [OrderStatus.Cancelled] = [],
    };

    /// <param name="from">Lọc từ ngày (yyyy-MM-dd)</param>
    /// <param name="to">Lọc đến ngày (yyyy-MM-dd)</param>
    [HttpGet]
    public async Task<IActionResult> GetAll(string? search, string? status, DateTime? from, DateTime? to, int page = 1, int pageSize = 10)
    {
        var q = db.Orders.Include(o => o.User).Include(o => o.Group).Include(o => o.Items).AsQueryable();
        if (!string.IsNullOrWhiteSpace(status)) q = q.Where(o => o.Status == status);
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

    [HttpPut("{id:int}/status")]
    public async Task<IActionResult> UpdateStatus(int id, UpdateOrderStatusRequest req)
    {
        var order = await db.Orders.Include(o => o.Items).Include(o => o.User).Include(o => o.Group)
            .AsSplitQuery().FirstOrDefaultAsync(o => o.Id == id);
        if (order == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        if (!Transitions.TryGetValue(order.Status, out var next) || !next.Contains(req.Status))
            return BadRequest(new { message = "Không thể chuyển sang trạng thái này" });

        if (req.Status == OrderStatus.Cancelled) await OrdersController.RestoreStockAsync(db, order);
        if (req.Status == OrderStatus.Completed && !order.IsPaid)
        {
            order.IsPaid = true; // COD: giao xong là đã thu tiền
            order.PaidAt = DateTime.Now;
        }
        order.Status = req.Status;
        order.UpdatedAt = DateTime.Now;
        await db.SaveChangesAsync();
        return Ok(OrderDto.From(order));
    }
}
