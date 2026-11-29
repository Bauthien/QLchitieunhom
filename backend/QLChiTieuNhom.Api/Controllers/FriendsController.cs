using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Models;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

public record FriendRequestBody(int UserId);

/// <summary>
/// [MEMBER] Bạn bè: tìm người dùng, gửi / nhận / hủy lời mời kết bạn, danh sách bạn bè.
/// Bạn bè dùng để thêm thẳng vào nhóm chi tiêu, không cần gửi mã mời.
/// </summary>
[ApiController]
[Route("api/friends")]
[Authorize]
public class FriendsController(AppDbContext db, RealtimeNotifier realtime, NotificationService notify) : ControllerBase
{
    /// <summary>Bạn bè + lời mời đã nhận + lời mời đã gửi.</summary>
    [HttpGet]
    public async Task<IActionResult> Get()
    {
        var uid = User.GetUserId();
        var rows = await db.Friendships.Include(f => f.Requester).Include(f => f.Addressee)
            .Where(f => f.RequesterId == uid || f.AddresseeId == uid)
            .OrderByDescending(f => f.RespondedAt ?? f.CreatedAt).ToListAsync();
        object Item(Friendship f)
        {
            var other = f.RequesterId == uid ? f.Addressee! : f.Requester!;
            return new
            {
                friendshipId = f.Id, f.Status, f.CreatedAt, since = f.RespondedAt,
                user = Public(other),
            };
        }
        return Ok(new
        {
            friends = rows.Where(f => f.Status == FriendStatus.Accepted).Select(Item).ToList(),
            incoming = rows.Where(f => f.Status == FriendStatus.Pending && f.AddresseeId == uid).Select(Item).ToList(),
            outgoing = rows.Where(f => f.Status == FriendStatus.Pending && f.RequesterId == uid).Select(Item).ToList(),
        });
    }

    /// <summary>
    /// Tìm người để kết bạn: đúng email / số điện thoại, hoặc tên có chứa từ khóa (từ 2 ký tự).
    /// Trả kèm quan hệ hiện tại: none / friend / incoming / outgoing.
    /// </summary>
    [HttpGet("search")]
    public async Task<IActionResult> Search(string? q)
    {
        var uid = User.GetUserId();
        var s = q?.Trim() ?? "";
        if (s.Length < 2) return Ok(Array.Empty<object>());
        var users = await db.Users
            .Where(u => u.Id != uid && !u.IsLocked && u.Role == Roles.Member &&
                        (u.Email == s || u.Phone == s || u.FullName.Contains(s)))
            .OrderBy(u => u.FullName).Take(15).ToListAsync();
        var ids = users.Select(u => u.Id).ToList();
        var rel = await db.Friendships
            .Where(f => (f.RequesterId == uid && ids.Contains(f.AddresseeId)) || (f.AddresseeId == uid && ids.Contains(f.RequesterId)))
            .ToListAsync();
        return Ok(users.Select(u =>
        {
            var f = rel.FirstOrDefault(x => x.RequesterId == u.Id || x.AddresseeId == u.Id);
            var relation = f == null ? "none"
                : f.Status == FriendStatus.Accepted ? "friend"
                : f.RequesterId == uid ? "outgoing" : "incoming";
            // Chỉ hiện email đầy đủ khi đã là bạn bè hoặc mình tìm đúng email / số điện thoại của họ (không cho dò tên để gom email)
            var showEmail = relation == "friend" || u.Email == s.ToLower() || u.Phone == s;
            return new { user = new { u.Id, u.FullName, Email = showEmail ? u.Email : MaskEmail(u.Email), u.AvatarUrl }, relation, friendshipId = f?.Id };
        }));
    }

    /// <summary>Gửi lời mời kết bạn. Nếu người kia đã mời mình trước thì thành bạn bè luôn.</summary>
    [HttpPost("requests")]
    public async Task<IActionResult> SendRequest(FriendRequestBody req)
    {
        var uid = User.GetUserId();
        if (req.UserId == uid) return BadRequest(new { message = "Không thể kết bạn với chính mình" });
        var target = await db.Users.FirstOrDefaultAsync(u => u.Id == req.UserId && !u.IsLocked && u.Role == Roles.Member);
        if (target == null) return NotFound(new { message = "Không tìm thấy người dùng" });

        var existing = await db.Friendships.FirstOrDefaultAsync(f =>
            (f.RequesterId == uid && f.AddresseeId == req.UserId) || (f.RequesterId == req.UserId && f.AddresseeId == uid));
        var me = await db.Users.FindAsync(uid);
        if (existing != null)
        {
            if (existing.Status == FriendStatus.Accepted) return Conflict(new { message = "Hai bạn đã là bạn bè" });
            if (existing.RequesterId == uid) return Conflict(new { message = "Bạn đã gửi lời mời, đang chờ đồng ý" });
            // Người kia đã mời mình -> đồng ý luôn
            existing.Status = FriendStatus.Accepted;
            existing.RespondedAt = DateTime.Now;
            await db.SaveChangesAsync();
            await realtime.FriendChanged(uid, req.UserId, "accepted", me!.FullName);
            await notify.NotifyAsync(req.UserId, "friend", $"{me.FullName} đã đồng ý kết bạn", null, "friends");
            return Ok(new { message = $"Bạn và {target.FullName} đã là bạn bè", status = FriendStatus.Accepted });
        }

        db.Friendships.Add(new Friendship { RequesterId = uid, AddresseeId = req.UserId });
        await db.SaveChangesAsync();
        await realtime.FriendChanged(uid, req.UserId, "request", me!.FullName);
        await notify.NotifyAsync(req.UserId, "friend", $"{me.FullName} gửi lời mời kết bạn", null, "friends:requests");
        return Ok(new { message = $"Đã gửi lời mời kết bạn tới {target.FullName}", status = FriendStatus.Pending });
    }

    [HttpPost("requests/{id:int}/accept")]
    public async Task<IActionResult> Accept(int id)
    {
        var uid = User.GetUserId();
        var f = await db.Friendships.FirstOrDefaultAsync(x => x.Id == id && x.AddresseeId == uid && x.Status == FriendStatus.Pending);
        if (f == null) return NotFound(new { message = "Không tìm thấy lời mời kết bạn" });
        f.Status = FriendStatus.Accepted;
        f.RespondedAt = DateTime.Now;
        await db.SaveChangesAsync();
        var me = await db.Users.FindAsync(uid);
        await realtime.FriendChanged(uid, f.RequesterId, "accepted", me!.FullName);
        await notify.NotifyAsync(f.RequesterId, "friend", $"{me.FullName} đã đồng ý kết bạn", null, "friends");
        return Ok(new { message = "Đã đồng ý kết bạn" });
    }

    /// <summary>Từ chối lời mời đã nhận, hoặc thu hồi lời mời đã gửi.</summary>
    [HttpDelete("requests/{id:int}")]
    public async Task<IActionResult> DeleteRequest(int id)
    {
        var uid = User.GetUserId();
        var f = await db.Friendships.FirstOrDefaultAsync(x => x.Id == id && x.Status == FriendStatus.Pending &&
                                                              (x.AddresseeId == uid || x.RequesterId == uid));
        if (f == null) return NotFound(new { message = "Không tìm thấy lời mời kết bạn" });
        db.Friendships.Remove(f);
        await db.SaveChangesAsync();
        var other = f.RequesterId == uid ? f.AddresseeId : f.RequesterId;
        await realtime.FriendChanged(uid, other, f.RequesterId == uid ? "cancelled" : "declined");
        return Ok(new { message = f.RequesterId == uid ? "Đã thu hồi lời mời" : "Đã từ chối lời mời" });
    }

    /// <summary>Hủy kết bạn.</summary>
    [HttpDelete("{userId:int}")]
    public async Task<IActionResult> Unfriend(int userId)
    {
        var uid = User.GetUserId();
        var f = await db.Friendships.FirstOrDefaultAsync(x => x.Status == FriendStatus.Accepted &&
            ((x.RequesterId == uid && x.AddresseeId == userId) || (x.RequesterId == userId && x.AddresseeId == uid)));
        if (f == null) return NotFound(new { message = "Hai bạn chưa là bạn bè" });
        db.Friendships.Remove(f);
        await db.SaveChangesAsync();
        await realtime.FriendChanged(uid, userId, "removed");
        return Ok(new { message = "Đã hủy kết bạn" });
    }

    /// <summary>Chỉ trả thông tin công khai: không trả địa chỉ, số điện thoại của người khác.</summary>
    private static object Public(User u) => new { u.Id, u.FullName, u.Email, u.AvatarUrl };

    /// <summary>lan@qlchitieu.com -> l***@qlchitieu.com</summary>
    private static string MaskEmail(string email)
    {
        var at = email.IndexOf('@');
        return at <= 1 ? "***" + email[Math.Max(at, 0)..] : $"{email[0]}***{email[at..]}";
    }
}
