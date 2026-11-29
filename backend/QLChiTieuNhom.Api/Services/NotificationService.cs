using Microsoft.AspNetCore.SignalR;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Hubs;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Services;

/// <summary>
/// Tạo thông báo trong app (lưu bảng Notifications) và đẩy realtime tới chuông thông báo.
/// Gọi SAU khi thao tác chính đã lưu thành công. Lỗi ở đây không làm hỏng thao tác chính.
/// </summary>
public class NotificationService(AppDbContext db, IHubContext<AppHub> hub, ILogger<NotificationService> log)
{
    public async Task NotifyAsync(IEnumerable<int> userIds, string type, string title, string? body = null, string? link = null)
    {
        var ids = userIds.Distinct().ToList();
        if (ids.Count == 0) return;
        try
        {
            foreach (var id in ids)
                db.Notifications.Add(new Notification { UserId = id, Type = type, Title = title, Body = body, Link = link });
            await db.SaveChangesAsync();
            await hub.Clients.Groups(ids.Select(id => $"user-{id}").ToList())
                .SendAsync("notification", new { type, title, body, link });
        }
        catch (Exception ex) { log.LogWarning(ex, "Không tạo được thông báo {Title}", title); }
    }

    public Task NotifyAsync(int userId, string type, string title, string? body = null, string? link = null) =>
        NotifyAsync([userId], type, title, body, link);
}
