using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

public record PersonalBudgetRequest(decimal MonthlyLimit);

/// <summary>
/// [MEMBER] Ngân sách cá nhân: đặt hạn mức chi mỗi tháng cho riêng mình, xem đã chi bao nhiêu.
/// Chi tiêu cá nhân = đơn mua riêng + phần mình phải chịu trong các nhóm.
/// </summary>
[ApiController]
[Route("api/me/budget")]
[Authorize]
public class MeController(AppDbContext db, GroupMoney money) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> Get(int? month, int? year)
    {
        var uid = User.GetUserId();
        var u = await db.Users.FindAsync(uid);
        if (u == null) return Unauthorized();
        var start = new DateTime(year ?? DateTime.Today.Year, month ?? DateTime.Today.Month, 1);
        var s = await money.PersonalSpendingAsync(uid, start, start.AddMonths(1));
        return Ok(new
        {
            month = start.Month, year = start.Year,
            monthlyLimit = u.PersonalMonthlyBudget,
            spent = s.Total,
            personalOrders = s.PersonalOrders,
            groupShare = s.GroupShare,
            byGroup = s.ByGroup.Select(g => new { g.groupId, g.groupName, g.amount }),
        });
    }

    [HttpPut]
    public async Task<IActionResult> Set(PersonalBudgetRequest req)
    {
        if (req.MonthlyLimit < 0 || req.MonthlyLimit > 1_000_000_000) return BadRequest(new { message = "Ngân sách không hợp lệ" });
        var u = await db.Users.FindAsync(User.GetUserId());
        if (u == null) return Unauthorized();
        u.PersonalMonthlyBudget = req.MonthlyLimit;
        u.PersonalBudgetAlert = null; // đặt lại mốc cảnh báo theo hạn mức mới
        await db.SaveChangesAsync();
        await money.CheckPersonalBudgetAsync(u.Id);
        return Ok(new { message = req.MonthlyLimit > 0 ? "Đã lưu ngân sách cá nhân" : "Đã tắt ngân sách cá nhân" });
    }
}
