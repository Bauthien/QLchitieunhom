using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Models;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

/// <param name="FromUserId">Bỏ trống = mình là người trả. Nếu mình là người nhận thì điền người đã trả cho mình (ghi nhận luôn).</param>
public record SettlementRequest(int? FromUserId, int ToUserId, decimal Amount, string? Note);

/// <summary>
/// [MEMBER] Công nợ trong nhóm: ai đang nợ ai bao nhiêu (tính từ trước đến nay), gợi ý trả nợ ít lần nhất, ghi nhận trả nợ.
/// Người nợ bấm "Đã trả" -> người nhận xác nhận thì mới trừ nợ. Người nhận tự ghi "đã nhận" thì trừ nợ luôn.
/// </summary>
[ApiController]
[Route("api/groups/{groupId:int}/debts")]
[Authorize]
public class GroupDebtsController(AppDbContext db, GroupMoney money, NotificationService notify, RealtimeNotifier realtime) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> Get(int groupId)
    {
        var uid = User.GetUserId();
        if (!await db.GroupMembers.AnyAsync(m => m.GroupId == groupId && m.UserId == uid))
            return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        var (balances, transfers) = await money.DebtsAsync(groupId);
        var settlements = await db.Settlements.Include(s => s.FromUser).Include(s => s.ToUser)
            .Where(s => s.GroupId == groupId).OrderByDescending(s => s.CreatedAt).Take(30).ToListAsync();
        return Ok(new
        {
            balances,
            transfers,
            myNet = balances.FirstOrDefault(b => b.UserId == uid)?.Net ?? 0,
            settlements = settlements.Select(s => new
            {
                s.Id, s.FromUserId, fromName = s.FromUser!.FullName, s.ToUserId, toName = s.ToUser!.FullName,
                s.Amount, s.Note, s.Status, s.CreatedAt, s.ConfirmedAt,
            }),
        });
    }

    [HttpPost("settlements")]
    public async Task<IActionResult> Create(int groupId, SettlementRequest req)
    {
        var uid = User.GetUserId();
        var memberIds = await db.GroupMembers.Where(m => m.GroupId == groupId).Select(m => m.UserId).ToListAsync();
        if (!memberIds.Contains(uid)) return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        var from = req.FromUserId ?? uid;
        if (from != uid && req.ToUserId != uid) return BadRequest(new { message = "Chỉ ghi được khoản mình trả hoặc mình nhận" });
        if (from == req.ToUserId) return BadRequest(new { message = "Người trả và người nhận phải khác nhau" });
        // Người kia có thể đã rời / bị xóa khỏi nhóm nhưng còn nợ cũ: chỉ cần từng ở trong nhóm
        var counterpart = from == uid ? req.ToUserId : from;
        if (!memberIds.Contains(counterpart) && !await db.GroupMemberPeriods.AnyAsync(p => p.GroupId == groupId && p.UserId == counterpart))
            return BadRequest(new { message = "Người này chưa từng ở trong nhóm" });
        if (req.Amount < 1000 || req.Amount % 1 != 0) return BadRequest(new { message = "Số tiền tối thiểu 1.000 ₫, là số nguyên" });

        var receiverRecords = req.ToUserId == uid; // người nhận tự ghi thì coi như đã xác nhận
        var s = new Settlement
        {
            GroupId = groupId, FromUserId = from, ToUserId = req.ToUserId, Amount = req.Amount,
            Note = string.IsNullOrWhiteSpace(req.Note) ? null : req.Note.Trim(),
            Status = receiverRecords ? "Confirmed" : "Pending", ConfirmedAt = receiverRecords ? DateTime.Now : null,
        };
        db.Settlements.Add(s);
        var names = await db.Users.Where(u => u.Id == from || u.Id == req.ToUserId).ToDictionaryAsync(u => u.Id, u => u.FullName);
        GroupLog.Add(db, groupId, uid, receiverRecords
            ? $"đã ghi nhận {names[from]} trả {OrderMoney.Money(s.Amount)}"
            : $"đã báo trả {names[req.ToUserId]} {OrderMoney.Money(s.Amount)} (chờ xác nhận)");
        await db.SaveChangesAsync();
        var other = receiverRecords ? from : req.ToUserId;
        await notify.NotifyAsync(other, "settlement",
            receiverRecords ? $"{names[uid]} đã xác nhận nhận {OrderMoney.Money(s.Amount)} từ bạn" : $"{names[uid]} báo đã trả bạn {OrderMoney.Money(s.Amount)}",
            receiverRecords ? null : "Vào mục Công nợ của nhóm để xác nhận", $"debts:{groupId}");
        await realtime.GroupChanged(groupId, "debt");
        return Ok(new { message = receiverRecords ? "Đã ghi nhận khoản trả nợ" : "Đã báo trả nợ, chờ người nhận xác nhận" });
    }

    /// <summary>Nhắc một người đang nợ mình trả tiền (gửi thông báo cho họ, kèm số tiền theo gợi ý trả nợ).</summary>
    [HttpPost("remind/{userId:int}")]
    public async Task<IActionResult> Remind(int groupId, int userId)
    {
        var uid = User.GetUserId();
        if (!await db.GroupMembers.AnyAsync(m => m.GroupId == groupId && m.UserId == uid))
            return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        var (_, transfers) = await money.DebtsAsync(groupId);
        var t = transfers.FirstOrDefault(x => x.FromUserId == userId && x.ToUserId == uid);
        if (t == null) return BadRequest(new { message = "Người này không nợ bạn" });
        var groupName = await db.Groups.Where(g => g.Id == groupId).Select(g => g.Name).FirstAsync();
        await notify.NotifyAsync(userId, "settlement", $"{t.ToName} nhắc bạn trả {OrderMoney.Money(t.Amount)}",
            $"Nhóm {groupName}. Vào mục Công nợ, chuyển tiền rồi bấm \"Tôi đã trả\"", $"debts:{groupId}");
        return Ok(new { message = $"Đã nhắc {t.FromName} trả {OrderMoney.Money(t.Amount)}" });
    }

    [HttpPost("settlements/{id:int}/confirm")]
    public async Task<IActionResult> Confirm(int groupId, int id)
    {
        var uid = User.GetUserId();
        var s = await db.Settlements.Include(x => x.ToUser).FirstOrDefaultAsync(x => x.Id == id && x.GroupId == groupId);
        if (s == null) return NotFound(new { message = "Không tìm thấy khoản trả nợ" });
        if (s.ToUserId != uid) return StatusCode(403, new { message = "Chỉ người nhận tiền được xác nhận" });
        if (s.Status != "Pending") return BadRequest(new { message = "Khoản này đã được xác nhận" });
        s.Status = "Confirmed";
        s.ConfirmedAt = DateTime.Now;
        GroupLog.Add(db, groupId, uid, $"đã xác nhận nhận {OrderMoney.Money(s.Amount)}");
        await db.SaveChangesAsync();
        await notify.NotifyAsync(s.FromUserId, "settlement", $"{s.ToUser!.FullName} đã xác nhận nhận {OrderMoney.Money(s.Amount)}", null, $"debts:{groupId}");
        await realtime.GroupChanged(groupId, "debt");
        return Ok(new { message = "Đã xác nhận" });
    }

    /// <summary>Người trả hủy, hoặc người nhận từ chối (chưa nhận được tiền) khoản đang chờ.</summary>
    [HttpDelete("settlements/{id:int}")]
    public async Task<IActionResult> Delete(int groupId, int id)
    {
        var uid = User.GetUserId();
        var s = await db.Settlements.FirstOrDefaultAsync(x => x.Id == id && x.GroupId == groupId);
        if (s == null) return NotFound(new { message = "Không tìm thấy khoản trả nợ" });
        if (s.Status != "Pending") return BadRequest(new { message = "Khoản đã xác nhận không xóa được" });
        if (s.FromUserId != uid && s.ToUserId != uid) return StatusCode(403, new { message = "Bạn không liên quan khoản này" });
        db.Settlements.Remove(s);
        await db.SaveChangesAsync();
        if (s.ToUserId == uid)
            await notify.NotifyAsync(s.FromUserId, "settlement", $"Khoản trả {OrderMoney.Money(s.Amount)} chưa được xác nhận", "Người nhận báo chưa nhận được tiền", $"debts:{groupId}");
        await realtime.GroupChanged(groupId, "debt");
        return Ok(new { message = s.ToUserId == uid ? "Đã từ chối" : "Đã hủy" });
    }
}
