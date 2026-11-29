using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>[ADMIN] Số liệu tổng quan cho trang Dashboard.</summary>
[ApiController]
[Route("api/admin/stats")]
[Authorize(Roles = Roles.Admin)]
public class AdminStatsController(AppDbContext db) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> Get()
    {
        var since = DateTime.Today.AddDays(-6);
        // Doanh thu: chỉ đơn đã giao xong (đơn chờ / đang giao còn có thể bị hủy, đơn trả hàng đã hoàn tiền), tính theo ngày hoàn thành
        var done = db.Orders.Where(o => o.Status == OrderStatus.Completed);
        var daily = await done.Where(o => (o.CompletedAt ?? o.CreatedAt) >= since)
            .GroupBy(o => (o.CompletedAt ?? o.CreatedAt).Date)
            .Select(g => new { date = g.Key, revenue = g.Sum(o => o.TotalAmount) })
            .ToListAsync();
        // Số đơn mới mỗi ngày (không tính đơn đã hủy)
        var placed = await db.Orders.Where(o => o.CreatedAt >= since && o.Status != OrderStatus.Cancelled)
            .GroupBy(o => o.CreatedAt.Date).Select(g => new { date = g.Key, orders = g.Count() }).ToListAsync();
        var last7 = Enumerable.Range(0, 7).Select(i => since.AddDays(i)).Select(d => new
        {
            date = d,
            revenue = daily.FirstOrDefault(v => v.date == d)?.revenue ?? 0,
            orders = placed.FirstOrDefault(v => v.date == d)?.orders ?? 0,
        });

        return Ok(new
        {
            users = await db.Users.CountAsync(),
            categories = await db.Categories.CountAsync(),
            products = await db.Products.CountAsync(),
            orders = await db.Orders.CountAsync(),
            pendingOrders = await db.Orders.CountAsync(o => o.Status == OrderStatus.Pending),
            revenue = await done.SumAsync(o => (decimal?)o.TotalAmount) ?? 0,
            lowStock = await db.Products.CountAsync(p => p.Stock <= 5),
            byStatus = await db.Orders.GroupBy(o => o.Status).Select(g => new { status = g.Key, count = g.Count() }).ToListAsync(),
            last7Days = last7,
        });
    }
}
