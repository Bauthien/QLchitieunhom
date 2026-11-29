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
    /// <param name="link">Lọc theo đúng nơi liên quan, VD "order:12"</param>
    /// <param name="groupId">Mọi thông báo của một nhóm (trang nhóm, công nợ, thu chi của nhóm đó)</param>
    public async Task<IActionResult> List(string? link, int? groupId, int page = 1, int pageSize = 15)
    {
        var uid = User.GetUserId();
        string? g1 = groupId == null ? null : $"group:{groupId}", g2 = groupId == null ? null : $"debts:{groupId}",
            g3 = groupId == null ? null : $"expenses:{groupId}";
        var paged = await db.Notifications.Where(n => n.UserId == uid && (link == null || n.Link == link)
                                                    && (groupId == null || n.Link == g1 || n.Link == g2 || n.Link == g3))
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
