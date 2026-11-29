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

    /// <summary>Lời mời kết bạn / chấp nhận / hủy kết bạn: báo cho cả hai người.</summary>
    /// <param name="action">request / accepted / declined / cancelled / removed</param>
    public Task FriendChanged(int fromUserId, int toUserId, string action, string? fromName = null) =>
        Send(hub.Clients.Groups([$"user-{fromUserId}", $"user-{toUserId}"]), "friendChanged",
            new { fromUserId, toUserId, action, fromName });

    /// <summary>Báo cho người vừa được thêm vào nhóm (họ chưa ở phòng group-{id}).</summary>
    public Task AddedToGroup(IEnumerable<int> userIds, int groupId, string groupName, string byName) =>
        Send(hub.Clients.Groups(userIds.Select(id => $"user-{id}").ToList()), "groupChanged",
            new { groupId, action = "added", groupName, byName });

    /// <summary>Admin thêm / sửa / xóa danh mục, sản phẩm: báo mọi người đang mở app tải lại trang chủ.</summary>
    public Task CatalogChanged(string what) => Send(hub.Clients.All, "catalogChanged", new { action = what });

    private async Task Send(IClientProxy clients, string method, object payload)
    {
        try { await clients.SendAsync(method, payload); }
        catch (Exception ex) { log.LogWarning(ex, "Không gửi được tin realtime {Method}", method); }
    }
}
