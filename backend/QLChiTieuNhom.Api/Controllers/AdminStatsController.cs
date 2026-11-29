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
        var valid = db.Orders.Where(o => o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned);
        var daily = await valid.Where(o => o.CreatedAt >= since)
            .GroupBy(o => o.CreatedAt.Date)
            .Select(g => new { date = g.Key, revenue = g.Sum(o => o.TotalAmount), orders = g.Count() })
            .ToListAsync();
        var last7 = Enumerable.Range(0, 7).Select(i => since.AddDays(i)).Select(d =>
        {
            var x = daily.FirstOrDefault(v => v.date == d);
            return new { date = d, revenue = x?.revenue ?? 0, orders = x?.orders ?? 0 };
        });

        return Ok(new
        {
            users = await db.Users.CountAsync(),
            categories = await db.Categories.CountAsync(),
            products = await db.Products.CountAsync(),
            orders = await db.Orders.CountAsync(),
            pendingOrders = await db.Orders.CountAsync(o => o.Status == OrderStatus.Pending),
            revenue = await valid.SumAsync(o => (decimal?)o.TotalAmount) ?? 0,
            lowStock = await db.Products.CountAsync(p => p.Stock <= 5),
            byStatus = await db.Orders.GroupBy(o => o.Status).Select(g => new { status = g.Key, count = g.Count() }).ToListAsync(),
            last7Days = last7,
        });
    }
}
