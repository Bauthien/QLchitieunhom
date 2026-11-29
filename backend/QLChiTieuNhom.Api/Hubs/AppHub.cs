using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Hubs;

/// <summary>
/// Kênh realtime (SignalR) tại /hubs/app. Khi app kết nối, server xếp kết nối vào các "phòng":
///   user-{id}  : nhận tin về đơn hàng của chính mình
///   admins     : admin nhận tin mọi đơn hàng
///   group-{id} : thành viên nhận tin khi nhóm có đơn mới, nạp quỹ, đổi ngân sách...
/// Server chỉ báo "có thay đổi", app tự gọi lại API để lấy dữ liệu mới.
/// </summary>
[Authorize]
public class AppHub(AppDbContext db) : Hub
{
    public override async Task OnConnectedAsync()
    {
        var uid = Context.User!.GetUserId();
        await Groups.AddToGroupAsync(Context.ConnectionId, $"user-{uid}");
        if (Context.User!.IsInRole(Roles.Admin)) await Groups.AddToGroupAsync(Context.ConnectionId, "admins");
        var groupIds = await db.GroupMembers.Where(m => m.UserId == uid).Select(m => m.GroupId).ToListAsync();
        foreach (var gid in groupIds) await Groups.AddToGroupAsync(Context.ConnectionId, $"group-{gid}");
        await base.OnConnectedAsync();
    }

    /// <summary>App gọi khi mở trang nhóm (ví dụ vừa tham gia nhóm sau lúc kết nối).</summary>
    public async Task WatchGroup(int groupId)
    {
        var uid = Context.User!.GetUserId();
        if (await db.GroupMembers.AnyAsync(m => m.GroupId == groupId && m.UserId == uid))
            await Groups.AddToGroupAsync(Context.ConnectionId, $"group-{groupId}");
    }
}
