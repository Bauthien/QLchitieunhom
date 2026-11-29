using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>[DÙNG CHUNG] Chuông thông báo: danh sách, số chưa đọc, đánh dấu đã đọc.</summary>
[ApiController]
[Route("api/notifications")]
[Authorize]
public class NotificationsController(AppDbContext db) : ControllerBase
{
    [HttpGet]
    /// <param name="link">Lọc theo nơi liên quan, VD "group:3" (thông báo mới nhất của một nhóm)</param>
    public async Task<IActionResult> List(string? link, int page = 1, int pageSize = 15)
    {
        var uid = User.GetUserId();
        var paged = await db.Notifications.Where(n => n.UserId == uid && (link == null || n.Link == link))
            .OrderByDescending(n => n.CreatedAt).ThenByDescending(n => n.Id)
            .Select(n => new { n.Id, n.Type, n.Title, n.Body, n.Link, n.IsRead, n.CreatedAt })
            .ToPagedAsync(page, pageSize);
        return Ok(paged);
    }

    [HttpGet("unread-count")]
    public async Task<IActionResult> UnreadCount()
    {
        var uid = User.GetUserId();
        return Ok(new { count = await db.Notifications.CountAsync(n => n.UserId == uid && !n.IsRead) });
    }

    [HttpPost("{id:int}/read")]
    public async Task<IActionResult> Read(int id)
    {
        var uid = User.GetUserId();
        await db.Notifications.Where(n => n.Id == id && n.UserId == uid).ExecuteUpdateAsync(s => s.SetProperty(n => n.IsRead, true));
        return Ok(new { message = "Đã đọc" });
    }

    [HttpPost("read-all")]
    public async Task<IActionResult> ReadAll()
    {
        var uid = User.GetUserId();
        await db.Notifications.Where(n => n.UserId == uid && !n.IsRead).ExecuteUpdateAsync(s => s.SetProperty(n => n.IsRead, true));
        return Ok(new { message = "Đã đánh dấu tất cả là đã đọc" });
    }
}
