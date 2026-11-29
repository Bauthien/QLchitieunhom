using Microsoft.AspNetCore.SignalR;
using QLChiTieuNhom.Api.Hubs;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Services;

/// <summary>Gửi tin realtime sau khi dữ liệu đã lưu. Lỗi gửi tin không làm hỏng thao tác chính.</summary>
public class RealtimeNotifier(IHubContext<AppHub> hub, ILogger<RealtimeNotifier> log)
{
    /// <param name="action">created / status / cancelled / paid / return-requested / return-approved / return-rejected / refunded</param>
    public async Task OrderChanged(Order o, string action)
    {
        var rooms = new List<string> { $"user-{o.UserId}", "admins" };
        if (o.GroupId.HasValue) rooms.Add($"group-{o.GroupId}");
        await Send(hub.Clients.Groups(rooms), "orderChanged",
            new { orderId = o.Id, code = o.Code, userId = o.UserId, groupId = o.GroupId, status = o.Status, action });
    }

    /// <param name="action">fund / updated / members</param>
    public Task GroupChanged(int groupId, string action) =>
        Send(hub.Clients.Group($"group-{groupId}"), "groupChanged", new { groupId, action });

    private async Task Send(IClientProxy clients, string method, object payload)
    {
        try { await clients.SendAsync(method, payload); }
        catch (Exception ex) { log.LogWarning(ex, "Không gửi được tin realtime {Method}", method); }
    }
}
