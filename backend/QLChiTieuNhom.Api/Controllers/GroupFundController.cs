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
/// [MEMBER] Quỹ chung của nhóm.
/// - Thành viên nạp quỹ bằng chuyển khoản VietQR (có nút giả lập "đã chuyển khoản" khi demo).
/// - Đặt hàng chọn "Quỹ nhóm" thì tiền trừ từ quỹ; quỹ không đủ thì không cho đặt.
/// - Đơn trả bằng quỹ bị hủy / trả hàng thì tiền tự quay lại quỹ.
/// Mục tiêu góp mỗi tháng = ngân sách tháng của nhóm, chia đều cho các thành viên.
/// </summary>
[ApiController]
[Route("api/groups/{groupId:int}/fund")]
[Authorize]
public class GroupFundController(AppDbContext db, PaymentQrService payment, RealtimeNotifier realtime, NotificationService notify,
    GroupMoney money) : ControllerBase
{
    private const decimal MinTopUp = 10_000;
    private const decimal MaxTopUp = 50_000_000;

    [HttpGet]
    public async Task<IActionResult> Get(int groupId, int page = 1, int pageSize = 10)
    {
        var uid = User.GetUserId();
        var g = await db.Groups.Include(x => x.Members).ThenInclude(m => m.User).FirstOrDefaultAsync(x => x.Id == groupId);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.Members.All(m => m.UserId != uid)) return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });

        var monthStart = new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1);
        var topUps = await db.GroupFundTransactions
            .Where(t => t.GroupId == groupId && t.Type == FundTxType.TopUp && t.Status == "Completed" && t.CompletedAt >= monthStart)
            .GroupBy(t => t.UserId).Select(x => new { userId = x.Key, amount = x.Sum(t => t.Amount) }).ToListAsync();
        var memberCount = g.Members.Count;
        var share = memberCount == 0 || g.MonthlyBudget == 0 ? 0 : Math.Ceiling(g.MonthlyBudget / memberCount / 1000) * 1000;
        var members = g.Members.Select(m => new
        {
            m.UserId, name = m.User!.FullName, avatarUrl = m.User.AvatarUrl,
            contributed = topUps.FirstOrDefault(t => t.userId == m.UserId)?.amount ?? 0,
            target = share,
        }).OrderByDescending(x => x.contributed).ToList();

        var history = db.GroupFundTransactions.Include(t => t.User)
            .Where(t => t.GroupId == groupId && (t.Status == "Completed" || t.UserId == uid))
            .OrderByDescending(t => t.CreatedAt).ThenByDescending(t => t.Id);
        var paged = await history.ToPagedAsync(page, pageSize);

        return Ok(new
        {
            groupId = g.Id, groupName = g.Name, g.OwnerId,
            balance = g.FundBalance,
            monthlyTarget = g.MonthlyBudget,
            contributedThisMonth = topUps.Sum(t => t.amount),
            sharePerMember = share,
            members,
            transactions = new PagedResult<object>(paged.Items.Select(t => (object)ToDto(t)).ToList(), paged.Page, paged.PageSize, paged.TotalItems, paged.TotalPages),
        });
    }

    /// <summary>Tạo yêu cầu nạp quỹ (chờ chuyển khoản) và trả về mã VietQR để quét.</summary>
    [HttpPost("topup")]
    public async Task<IActionResult> TopUp(int groupId, FundTopUpRequest req)
    {
        var uid = User.GetUserId();
        if (!await db.GroupMembers.AnyAsync(m => m.GroupId == groupId && m.UserId == uid))
            return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        if (req.Amount < MinTopUp || req.Amount > MaxTopUp)
            return BadRequest(new { message = $"Số tiền nạp từ {OrderMoney.Money(MinTopUp)} đến {OrderMoney.Money(MaxTopUp)}" });
        if (req.Amount % 1000 != 0) return BadRequest(new { message = "Số tiền nạp phải là bội số của 1.000 ₫" });

        var t = new GroupFundTransaction
        {
            Code = await OrderMoney.NewFundCodeAsync(db, "NQ"),
            GroupId = groupId, UserId = uid, Type = FundTxType.TopUp, Amount = req.Amount, Status = "Pending",
            Note = "Nạp quỹ nhóm",
        };
        db.GroupFundTransactions.Add(t);
        await db.SaveChangesAsync();
        return Ok(new { transaction = ToDto(t), payment = payment.BuildTransfer((long)t.Amount, $"NAP QUY {t.Code}") });
    }

    /// <summary>Giả lập ngân hàng báo đã nhận tiền: cộng vào quỹ (dùng khi demo, thay cho webhook ngân hàng).</summary>
    [HttpPost("topup/{txId:int}/simulate")]
    public async Task<IActionResult> SimulateTopUp(int groupId, int txId)
    {
        var t = await db.GroupFundTransactions.FirstOrDefaultAsync(x => x.Id == txId && x.GroupId == groupId && x.UserId == User.GetUserId());
        if (t == null) return NotFound(new { message = "Không tìm thấy giao dịch nạp quỹ" });
        if (t.Status != "Pending") return BadRequest(new { message = "Giao dịch đã hoàn tất" });
        if (!await db.GroupMembers.AnyAsync(m => m.GroupId == groupId && m.UserId == t.UserId))
            return BadRequest(new { message = "Bạn không còn ở trong nhóm, không nạp quỹ được nữa" });

        await using var tx = await db.Database.BeginTransactionAsync();
        // Đổi trạng thái có điều kiện "đang chờ": bấm nhiều lần / hai yêu cầu cùng lúc thì chỉ một lần được cộng quỹ
        var now = DateTime.Now;
        var claimed = await db.GroupFundTransactions.Where(x => x.Id == t.Id && x.Status == "Pending")
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.Status, "Completed").SetProperty(x => x.CompletedAt, now));
        if (claimed == 0) return BadRequest(new { message = "Giao dịch đã hoàn tất" });
        var amount = t.Amount;
        await db.Groups.Where(g => g.Id == groupId)
            .ExecuteUpdateAsync(s => s.SetProperty(g => g.FundBalance, g => g.FundBalance + amount));
        t.Status = "Completed";
        t.CompletedAt = now;
        db.Entry(t).State = EntityState.Unchanged; // đã lưu bằng câu lệnh trên
        GroupLog.Add(db, groupId, t.UserId, $"đã nạp {OrderMoney.Money(t.Amount)} vào quỹ");
        await db.SaveChangesAsync();
        await tx.CommitAsync();
        await realtime.GroupChanged(groupId, "fund");
        var info = await db.Groups.Where(g => g.Id == groupId)
            .Select(g => new { g.Name, me = db.Users.Where(u => u.Id == t.UserId).Select(u => u.FullName).First(),
                               others = g.Members.Where(m => m.UserId != t.UserId).Select(m => m.UserId).ToList() }).FirstAsync();
        await notify.NotifyAsync(info.others, "fund", $"{info.me} đã nạp {OrderMoney.Money(t.Amount)} vào quỹ {info.Name}", null, $"group:{groupId}");
        var balance = await db.Groups.Where(g => g.Id == groupId).Select(g => g.FundBalance).FirstAsync();
        return Ok(new { transaction = ToDto(t), balance });
    }

    /// <summary>
    /// Trưởng nhóm trả lại toàn bộ tiền quỹ còn lại cho người đã nạp, theo phần tiền của từng người còn trong quỹ
    /// (đã nạp − đã dùng trả đơn). Dùng khi giải tán nhóm hoặc không dùng quỹ nữa. Phần không rõ người nạp (dữ liệu cũ) trả về trưởng nhóm.
    /// </summary>
    [HttpPost("return")]
    public async Task<IActionResult> ReturnAll(int groupId)
    {
        var uid = User.GetUserId();
        var g = await db.Groups.FindAsync(groupId);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.OwnerId != uid) return StatusCode(403, new { message = "Chỉ trưởng nhóm được trả lại quỹ" });
        if (g.FundBalance <= 0) return BadRequest(new { message = "Quỹ đang trống" });

        var (_, left) = await money.FundLedgerAsync(groupId);
        var parts = left.Where(x => x.Value >= 1).ToDictionary(x => x.Key, x => Math.Floor(x.Value));
        var balance = g.FundBalance;
        var attributed = parts.Values.Sum();
        if (attributed > balance) // không xảy ra nếu dữ liệu khớp; phòng hờ thì chia theo tỷ lệ cho đúng số dư
        {
            var scaled = parts.ToDictionary(x => x.Key, x => Math.Floor(x.Value * balance / attributed));
            parts = scaled;
            attributed = parts.Values.Sum();
        }
        var rest = balance - attributed; // phần lẻ / tiền không rõ người nạp
        if (rest > 0) parts[g.OwnerId] = parts.GetValueOrDefault(g.OwnerId) + rest;

        await using var tx = await db.Database.BeginTransactionAsync();
        // Về 0 chỉ khi số dư chưa đổi (có người vừa đặt đơn bằng quỹ thì làm lại)
        if (await db.Groups.Where(x => x.Id == groupId && x.FundBalance == balance)
                .ExecuteUpdateAsync(s => s.SetProperty(x => x.FundBalance, 0m)) == 0)
            return BadRequest(new { message = "Số dư quỹ vừa thay đổi, vui lòng thử lại" });
        foreach (var (userId, amount) in parts)
            db.GroupFundTransactions.Add(new GroupFundTransaction
            {
                Code = await OrderMoney.NewFundCodeAsync(db, "TL"),
                GroupId = groupId, UserId = userId, Type = FundTxType.Withdraw, Amount = amount, Status = "Completed",
                Note = "Trả lại tiền quỹ còn lại", CompletedAt = DateTime.Now,
            });
        GroupLog.Add(db, groupId, uid, $"đã trả lại {OrderMoney.Money(balance)} tiền quỹ cho {parts.Count} người");
        await db.SaveChangesAsync();
        await tx.CommitAsync();
        foreach (var (userId, amount) in parts)
            await notify.NotifyAsync(userId, "fund", $"Nhóm {g.Name} trả lại bạn {OrderMoney.Money(amount)} tiền quỹ",
                "Phần tiền bạn nạp mà chưa dùng hết", $"group:{groupId}");
        await realtime.GroupChanged(groupId, "fund");
        return Ok(new { message = $"Đã trả lại {OrderMoney.Money(balance)} cho {parts.Count} người", returned = parts.Select(x => new { userId = x.Key, amount = x.Value }) });
    }

    /// <summary>Hủy yêu cầu nạp quỹ chưa chuyển khoản.</summary>
    [HttpDelete("topup/{txId:int}")]
    public async Task<IActionResult> CancelTopUp(int groupId, int txId)
    {
        var t = await db.GroupFundTransactions.FirstOrDefaultAsync(x => x.Id == txId && x.GroupId == groupId && x.UserId == User.GetUserId());
        if (t == null) return NotFound(new { message = "Không tìm thấy giao dịch nạp quỹ" });
        if (t.Status != "Pending") return BadRequest(new { message = "Giao dịch đã hoàn tất, không hủy được" });
        db.GroupFundTransactions.Remove(t);
        await db.SaveChangesAsync();
        return Ok(new { message = "Đã hủy yêu cầu nạp quỹ" });
    }

    private static object ToDto(GroupFundTransaction t) => new
    {
        t.Id, t.Code, t.Type, t.Amount, t.Status, t.OrderId, t.Note, t.CreatedAt, t.CompletedAt,
        t.UserId, userName = t.User?.FullName ?? "",
    };
}
