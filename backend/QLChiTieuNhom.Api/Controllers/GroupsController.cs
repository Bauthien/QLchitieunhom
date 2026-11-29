using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Dtos;
using QLChiTieuNhom.Api.Models;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>
/// [MEMBER] Nhóm chi tiêu: tạo nhóm, tham gia bằng mã mời, xem thống kê chi tiêu nhóm.
/// Chi tiêu nhóm = tổng các đơn hàng (không bị hủy) được đặt cho nhóm.
/// </summary>
[ApiController]
[Route("api/groups")]
[Authorize]
public class GroupsController(AppDbContext db, RealtimeNotifier realtime) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> MyGroups()
    {
        var uid = User.GetUserId();
        var monthStart = new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1);
        var list = await db.Groups.Where(g => g.Members.Any(m => m.UserId == uid))
            .OrderByDescending(g => g.CreatedAt)
            .Select(g => new
            {
                g.Id, g.Name, g.Description, g.InviteCode, g.MonthlyBudget, g.FundBalance, g.OwnerId,
                ownerName = g.Owner!.FullName,
                memberCount = g.Members.Count,
                spentThisMonth = g.Orders.Where(o => o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned && o.CreatedAt >= monthStart).Sum(o => (decimal?)o.TotalAmount) ?? 0,
                isOwner = g.OwnerId == uid,
            }).ToListAsync();
        return Ok(list);
    }

    [HttpPost]
    public async Task<IActionResult> Create(CreateGroupRequest req)
    {
        if (req.MonthlyBudget < 0) return BadRequest(new { message = "Ngân sách không hợp lệ" });
        var uid = User.GetUserId();
        string code;
        do { code = Convert.ToHexString(Guid.NewGuid().ToByteArray())[..6]; }
        while (await db.Groups.AnyAsync(g => g.InviteCode == code));

        var g = new Group { Name = req.Name.Trim(), Description = req.Description, MonthlyBudget = req.MonthlyBudget, OwnerId = uid, InviteCode = code };
        g.Members.Add(new GroupMember { UserId = uid });
        db.Groups.Add(g);
        await db.SaveChangesAsync();
        return Ok(new { g.Id, g.InviteCode });
    }

    [HttpPost("join")]
    public async Task<IActionResult> Join(JoinGroupRequest req)
    {
        var uid = User.GetUserId();
        var g = await db.Groups.FirstOrDefaultAsync(x => x.InviteCode == req.InviteCode.Trim().ToUpper());
        if (g == null) return NotFound(new { message = "Mã mời không đúng" });
        if (await db.GroupMembers.AnyAsync(m => m.GroupId == g.Id && m.UserId == uid))
            return Conflict(new { message = "Bạn đã ở trong nhóm này" });
        db.GroupMembers.Add(new GroupMember { GroupId = g.Id, UserId = uid });
        await db.SaveChangesAsync();
        await realtime.GroupChanged(g.Id, "members");
        return Ok(new { g.Id, g.Name });
    }

    /// <summary>Chi tiết nhóm + thống kê chi tiêu (theo thành viên, theo danh mục, theo tháng).</summary>
    [HttpGet("{id:int}")]
    public async Task<IActionResult> Detail(int id, int? month, int? year)
    {
        var uid = User.GetUserId();
        var g = await db.Groups.Include(x => x.Owner).Include(x => x.Members).ThenInclude(m => m.User)
            .FirstOrDefaultAsync(x => x.Id == id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.Members.All(m => m.UserId != uid)) return Forbid();

        var y = year ?? DateTime.Today.Year;
        var mth = month ?? DateTime.Today.Month;
        var start = new DateTime(y, mth, 1);
        var end = start.AddMonths(1);

        var orders = await db.Orders.Include(o => o.User).Include(o => o.Items)
            .Where(o => o.GroupId == id && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned && o.CreatedAt >= start && o.CreatedAt < end)
            .OrderByDescending(o => o.CreatedAt).AsSplitQuery().ToListAsync();

        var productIds = orders.SelectMany(o => o.Items).Select(i => i.ProductId).Distinct().ToList();
        var productCats = await db.Products.Where(p => productIds.Contains(p.Id))
            .Select(p => new { p.Id, cat = p.Category!.Name }).ToDictionaryAsync(p => p.Id, p => p.cat);

        var total = orders.Sum(o => o.TotalAmount);
        var memberCount = g.Members.Count;
        var share = memberCount == 0 ? 0 : Math.Round(total / memberCount);

        var members = g.Members.Select(m =>
        {
            var paid = orders.Where(o => o.UserId == m.UserId).Sum(o => o.TotalAmount);
            return new
            {
                m.UserId, name = m.User!.FullName, email = m.User.Email, m.JoinedAt,
                isOwner = m.UserId == g.OwnerId,
                paid,
                orderCount = orders.Count(o => o.UserId == m.UserId),
                balance = paid - share, // > 0: được nhận lại, < 0: cần đóng thêm
            };
        }).OrderByDescending(x => x.paid).ToList();

        var byCategory = orders.SelectMany(o => o.Items)
            .GroupBy(i => productCats.GetValueOrDefault(i.ProductId, "Khác"))
            .Select(x => new { category = x.Key, amount = x.Sum(i => i.UnitPrice * i.Quantity) })
            .OrderByDescending(x => x.amount).ToList();

        // Chi tiêu 6 tháng gần nhất (tính đến tháng đang xem) cho biểu đồ cột
        var from6 = start.AddMonths(-5);
        var raw = await db.Orders.Where(o => o.GroupId == id && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned && o.CreatedAt >= from6 && o.CreatedAt < end)
            .GroupBy(o => new { o.CreatedAt.Year, o.CreatedAt.Month })
            .Select(x => new { x.Key.Year, x.Key.Month, total = x.Sum(o => o.TotalAmount) }).ToListAsync();
        var monthly = Enumerable.Range(0, 6).Select(i => from6.AddMonths(i)).Select(d => new
        {
            year = d.Year, month = d.Month,
            total = raw.FirstOrDefault(r => r.Year == d.Year && r.Month == d.Month)?.total ?? 0,
        });

        return Ok(new
        {
            g.Id, g.Name, g.Description, g.InviteCode, g.MonthlyBudget, g.FundBalance, g.OwnerId, ownerName = g.Owner!.FullName,
            monthly,
            isOwner = g.OwnerId == uid,
            month = mth, year = y,
            totalSpent = total,
            sharePerMember = share,
            members,
            byCategory,
            orders = orders.Select(o => OrderDto.From(o, withItems: false)),
        });
    }

    /// <summary>Trưởng nhóm sửa tên, mô tả, ngân sách tháng sau khi đã tạo nhóm.</summary>
    [HttpPut("{id:int}")]
    public async Task<IActionResult> Update(int id, UpdateGroupRequest req)
    {
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.OwnerId != User.GetUserId()) return StatusCode(403, new { message = "Chỉ trưởng nhóm được sửa thông tin nhóm" });
        if (req.MonthlyBudget < 0) return BadRequest(new { message = "Ngân sách không hợp lệ" });
        g.Name = req.Name.Trim();
        g.Description = string.IsNullOrWhiteSpace(req.Description) ? null : req.Description.Trim();
        g.MonthlyBudget = req.MonthlyBudget;
        await db.SaveChangesAsync();
        await realtime.GroupChanged(g.Id, "updated");
        return Ok(new { g.Id, g.Name, g.Description, g.MonthlyBudget });
    }

    /// <summary>Đơn hàng của nhóm trong tháng: mới nhất trước, có phân trang (mặc định 10 đơn/trang).</summary>
    [HttpGet("{id:int}/orders")]
    public async Task<IActionResult> Orders(int id, int? month, int? year, int page = 1, int pageSize = 10)
    {
        var uid = User.GetUserId();
        if (!await db.GroupMembers.AnyAsync(m => m.GroupId == id && m.UserId == uid))
            return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        var start = new DateTime(year ?? DateTime.Today.Year, month ?? DateTime.Today.Month, 1);
        var end = start.AddMonths(1);
        var q = db.Orders.Include(o => o.User).Include(o => o.Group).Include(o => o.Items)
            .Where(o => o.GroupId == id && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned && o.CreatedAt >= start && o.CreatedAt < end)
            .OrderByDescending(o => o.CreatedAt).ThenByDescending(o => o.Id);
        var paged = await q.AsSplitQuery().ToPagedAsync(page, pageSize);
        return Ok(new PagedResult<OrderDto>(paged.Items.Select(o => OrderDto.From(o, withItems: false)).ToList(),
            paged.Page, paged.PageSize, paged.TotalItems, paged.TotalPages));
    }

    /// <summary>
    /// Thành viên thêm bạn bè của mình vào nhóm (chỉ thêm được người đã là bạn bè).
    /// Người được thêm nhận thông báo realtime và thấy nhóm ngay trong danh sách.
    /// </summary>
    [HttpPost("{id:int}/members")]
    public async Task<IActionResult> AddMembers(int id, AddMembersRequest req)
    {
        var uid = User.GetUserId();
        var g = await db.Groups.Include(x => x.Members).FirstOrDefaultAsync(x => x.Id == id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.Members.All(m => m.UserId != uid)) return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        var ids = (req.UserIds ?? []).Distinct().Where(x => x != uid).ToList();
        if (ids.Count == 0) return BadRequest(new { message = "Hãy chọn ít nhất một người bạn" });

        var friendIds = await db.Friendships
            .Where(f => f.Status == FriendStatus.Accepted && (f.RequesterId == uid || f.AddresseeId == uid))
            .Select(f => f.RequesterId == uid ? f.AddresseeId : f.RequesterId).ToListAsync();
        var notFriend = ids.Except(friendIds).ToList();
        if (notFriend.Count > 0) return BadRequest(new { message = "Chỉ thêm được người đã là bạn bè của bạn" });

        var already = g.Members.Select(m => m.UserId).ToHashSet();
        var toAdd = await db.Users.Where(u => ids.Contains(u.Id) && !already.Contains(u.Id) && !u.IsLocked).ToListAsync();
        if (toAdd.Count == 0) return BadRequest(new { message = "Những người này đã ở trong nhóm" });
        foreach (var u in toAdd) g.Members.Add(new GroupMember { UserId = u.Id });
        await db.SaveChangesAsync();

        var me = await db.Users.FindAsync(uid);
        await realtime.AddedToGroup(toAdd.Select(u => u.Id), g.Id, g.Name, me!.FullName);
        await realtime.GroupChanged(g.Id, "members");
        return Ok(new { message = $"Đã thêm {string.Join(", ", toAdd.Select(u => u.FullName))} vào nhóm", added = toAdd.Count });
    }

    [HttpPost("{id:int}/leave")]
    public async Task<IActionResult> Leave(int id)
    {
        var uid = User.GetUserId();
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.OwnerId == uid) return BadRequest(new { message = "Trưởng nhóm không thể rời nhóm, hãy xóa nhóm nếu muốn" });
        var m = await db.GroupMembers.FindAsync(id, uid);
        if (m == null) return NotFound(new { message = "Bạn không ở trong nhóm" });
        db.GroupMembers.Remove(m);
        await db.SaveChangesAsync();
        await realtime.GroupChanged(id, "members");
        return Ok(new { message = "Đã rời nhóm" });
    }

    [HttpDelete("{id:int}/members/{userId:int}")]
    public async Task<IActionResult> RemoveMember(int id, int userId)
    {
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.OwnerId != User.GetUserId()) return StatusCode(403, new { message = "Chỉ trưởng nhóm được xóa thành viên" });
        if (userId == g.OwnerId) return BadRequest(new { message = "Không thể xóa trưởng nhóm" });
        var m = await db.GroupMembers.FindAsync(id, userId);
        if (m == null) return NotFound(new { message = "Thành viên không tồn tại" });
        db.GroupMembers.Remove(m);
        await db.SaveChangesAsync();
        await realtime.GroupChanged(id, "members");
        return Ok(new { message = "Đã xóa thành viên khỏi nhóm" });
    }

    [HttpDelete("{id:int}")]
    public async Task<IActionResult> Delete(int id)
    {
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.OwnerId != User.GetUserId()) return StatusCode(403, new { message = "Chỉ trưởng nhóm được xóa nhóm" });
        db.Groups.Remove(g);
        await db.SaveChangesAsync();
        return Ok(new { message = "Đã xóa nhóm" });
    }
}
