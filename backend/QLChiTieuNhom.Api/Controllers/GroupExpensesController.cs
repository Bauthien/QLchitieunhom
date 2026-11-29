using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Models;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

public record ShareInput(int UserId, decimal Value = 0);
public record ExpenseRequest(string Type, string Title, decimal Amount, string? Category, int PaidById, DateTime? Date,
    string SplitMode, string? Note, List<ShareInput> Shares);

/// <summary>
/// [MEMBER] Thu chi nhóm tự ghi (ngoài đơn mua trong app): tiền điện, tiền chợ, vé xe...
/// Chọn người trả, người cùng chịu và cách chia: chia đều / theo số tiền / theo % / theo phần.
/// Ai cũng thêm được; sửa / xóa: người tạo, người trả, trưởng nhóm, phó nhóm.
/// </summary>
[ApiController]
[Route("api/groups/{groupId:int}/expenses")]
[Authorize]
public class GroupExpensesController(AppDbContext db, GroupMoney money, NotificationService notify, RealtimeNotifier realtime,
    FileStorageService files) : ControllerBase
{
    /// <summary>
    /// Lịch sử thu chi: theo tháng (bỏ month = cả năm / mọi lúc), tìm theo nội dung / ghi chú,
    /// lọc theo loại (Expense / Income), danh mục, người trả.
    /// </summary>
    [HttpGet]
    public async Task<IActionResult> List(int groupId, int? month, int? year, string? search, string? type, string? category,
        int? paidById, int page = 1, int pageSize = 10)
    {
        if (!await IsMember(groupId)) return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        var q0 = db.GroupExpenses.Include(e => e.PaidBy).Include(e => e.Shares).ThenInclude(s => s.User)
            .Where(e => e.GroupId == groupId);
        if (year.HasValue && month.HasValue)
        {
            var start = new DateTime(year.Value, month.Value, 1);
            q0 = q0.Where(e => e.Date >= start && e.Date < start.AddMonths(1));
        }
        else if (year.HasValue) q0 = q0.Where(e => e.Date.Year == year.Value);
        if (!string.IsNullOrWhiteSpace(search))
        {
            var s = search.Trim();
            q0 = q0.Where(e => e.Title.Contains(s) || (e.Note != null && e.Note.Contains(s)));
        }
        if (!string.IsNullOrWhiteSpace(type)) q0 = q0.Where(e => e.Type == type);
        if (!string.IsNullOrWhiteSpace(category)) q0 = q0.Where(e => e.Category == category);
        if (paidById.HasValue) q0 = q0.Where(e => e.PaidById == paidById);
        var q = q0.OrderByDescending(e => e.Date).ThenByDescending(e => e.Id);
        var paged = await q.AsSplitQuery().ToPagedAsync(page, pageSize);
        return Ok(new PagedResult<object>(paged.Items.Select(ToDto).ToList(), paged.Page, paged.PageSize, paged.TotalItems, paged.TotalPages));
    }

    /// <summary>
    /// Tóm tắt thu chi tự ghi trong tháng: tổng chi, tổng thu, số khoản,
    /// mình đã trả hộ bao nhiêu và phần mình phải chịu bao nhiêu.
    /// </summary>
    [HttpGet("summary")]
    public async Task<IActionResult> Summary(int groupId, int? month, int? year)
    {
        var uid = User.GetUserId();
        if (!await IsMember(groupId)) return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        var start = new DateTime(year ?? DateTime.Today.Year, month ?? DateTime.Today.Month, 1);
        var list = await db.GroupExpenses.Include(e => e.Shares)
            .Where(e => e.GroupId == groupId && e.Date >= start && e.Date < start.AddMonths(1)).ToListAsync();
        var spend = list.Where(e => e.Type == ExpenseType.Expense).ToList();
        var income = list.Where(e => e.Type == ExpenseType.Income).ToList();
        return Ok(new
        {
            month = start.Month, year = start.Year,
            count = list.Count,
            totalExpense = spend.Sum(e => e.Amount),
            totalIncome = income.Sum(e => e.Amount),
            myPaid = spend.Where(e => e.PaidById == uid).Sum(e => e.Amount),
            myShare = spend.SelectMany(e => e.Shares).Where(s => s.UserId == uid).Sum(s => s.Amount),
            myIncomeShare = income.SelectMany(e => e.Shares).Where(s => s.UserId == uid).Sum(s => s.Amount),
            myIncomeHeld = income.Where(e => e.PaidById == uid).Sum(e => e.Amount),
        });
    }

    [HttpPost]
    public async Task<IActionResult> Create(int groupId, ExpenseRequest req)
    {
        var uid = User.GetUserId();
        if (!await IsMember(groupId)) return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        var ended = await EndedMessage(groupId);
        if (ended != null) return BadRequest(new { message = ended });
        var e = new GroupExpense { GroupId = groupId, CreatedById = uid };
        var error = await Apply(e, req, new HashSet<int>());
        if (error != null) return BadRequest(new { message = error });
        db.GroupExpenses.Add(e);
        var me = await db.Users.FindAsync(uid);
        GroupLog.Add(db, groupId, uid, $"đã ghi khoản {(e.Type == ExpenseType.Income ? "thu" : "chi")} \"{e.Title}\" {OrderMoney.Money(e.Amount)}");
        await db.SaveChangesAsync();
        await AfterChange(groupId, e, $"{me!.FullName} đã ghi khoản {(e.Type == ExpenseType.Income ? "thu" : "chi")} \"{e.Title}\"");
        return Ok(ToDto(await Load(e.Id)));
    }

    [HttpPut("{id:int}")]
    public async Task<IActionResult> Update(int groupId, int id, ExpenseRequest req)
    {
        var e = await db.GroupExpenses.Include(x => x.Shares).FirstOrDefaultAsync(x => x.Id == id && x.GroupId == groupId);
        if (e == null) return NotFound(new { message = "Không tìm thấy khoản thu chi" });
        if (!await CanEdit(e)) return StatusCode(403, new { message = "Chỉ người tạo, người trả, trưởng nhóm hoặc phó nhóm được sửa" });
        // Người đã có trong khoản này (kể cả đã rời nhóm) vẫn giữ được khi sửa khoản cũ
        var before = e.Shares.ToDictionary(x => x.UserId, x => x.Amount);
        var allowed = before.Keys.Append(e.PaidById).ToHashSet();
        db.GroupExpenseShares.RemoveRange(e.Shares);
        e.Shares.Clear();
        var error = await Apply(e, req, allowed);
        if (error != null) return BadRequest(new { message = error });
        GroupLog.Add(db, groupId, User.GetUserId(), $"đã sửa khoản \"{e.Title}\" thành {OrderMoney.Money(e.Amount)}");
        await db.SaveChangesAsync();
        await AfterChange(groupId, e, null);
        // Báo cho người bị đổi phần phải chịu (thêm, bớt, đổi số tiền)
        var me = (await db.Users.FindAsync(User.GetUserId()))!.FullName;
        var after = e.Shares.ToDictionary(x => x.UserId, x => x.Amount);
        var current = await db.GroupMembers.Where(m => m.GroupId == groupId).Select(m => m.UserId).ToListAsync();
        foreach (var u in before.Keys.Union(after.Keys).Where(u => u != User.GetUserId() && before.GetValueOrDefault(u) != after.GetValueOrDefault(u)))
            await notify.NotifyAsync(u, "expense", $"{me} đã sửa khoản \"{e.Title}\"",
                $"Phần của bạn: {OrderMoney.Money(before.GetValueOrDefault(u))} → {OrderMoney.Money(after.GetValueOrDefault(u))}",
                current.Contains(u) ? $"expenses:{groupId}" : $"debts:{groupId}"); // người đã rời chỉ xem được trang Công nợ
        return Ok(ToDto(await Load(e.Id)));
    }

    /// <summary>Đính kèm / thay ảnh hóa đơn cho khoản thu chi.</summary>
    [HttpPost("{id:int}/receipt")]
    public async Task<IActionResult> UploadReceipt(int groupId, int id, IFormFile? image)
    {
        var e = await db.GroupExpenses.FirstOrDefaultAsync(x => x.Id == id && x.GroupId == groupId);
        if (e == null) return NotFound(new { message = "Không tìm thấy khoản thu chi" });
        if (!await CanEdit(e)) return StatusCode(403, new { message = "Chỉ người tạo, người trả, trưởng nhóm hoặc phó nhóm được sửa" });
        if (image == null) return BadRequest(new { message = "Vui lòng chọn ảnh hóa đơn" });
        var url = await files.SaveImageAsync(image, "receipts");
        files.Delete(e.ReceiptUrl);
        e.ReceiptUrl = url;
        await db.SaveChangesAsync();
        await realtime.GroupChanged(groupId, "expense");
        return Ok(ToDto(await Load(e.Id)));
    }

    [HttpDelete("{id:int}/receipt")]
    public async Task<IActionResult> DeleteReceipt(int groupId, int id)
    {
        var e = await db.GroupExpenses.FirstOrDefaultAsync(x => x.Id == id && x.GroupId == groupId);
        if (e == null) return NotFound(new { message = "Không tìm thấy khoản thu chi" });
        if (!await CanEdit(e)) return StatusCode(403, new { message = "Chỉ người tạo, người trả, trưởng nhóm hoặc phó nhóm được sửa" });
        files.Delete(e.ReceiptUrl);
        e.ReceiptUrl = null;
        await db.SaveChangesAsync();
        return Ok(ToDto(await Load(e.Id)));
    }

    [HttpDelete("{id:int}")]
    public async Task<IActionResult> Delete(int groupId, int id)
    {
        var e = await db.GroupExpenses.FirstOrDefaultAsync(x => x.Id == id && x.GroupId == groupId);
        if (e == null) return NotFound(new { message = "Không tìm thấy khoản thu chi" });
        if (!await CanEdit(e)) return StatusCode(403, new { message = "Chỉ người tạo, người trả, trưởng nhóm hoặc phó nhóm được xóa" });
        var affected = await db.GroupExpenseShares.Where(x => x.ExpenseId == e.Id && x.UserId != User.GetUserId()).Select(x => x.UserId).ToListAsync();
        var currentIds = await db.GroupMembers.Where(m => m.GroupId == groupId).Select(m => m.UserId).ToListAsync();
        files.Delete(e.ReceiptUrl);
        db.GroupExpenses.Remove(e);
        GroupLog.Add(db, groupId, User.GetUserId(), $"đã xóa khoản \"{e.Title}\" {OrderMoney.Money(e.Amount)}");
        await db.SaveChangesAsync();
        await realtime.GroupChanged(groupId, "expense");
        var me = (await db.Users.FindAsync(User.GetUserId()))!.FullName;
        foreach (var u in affected)
            await notify.NotifyAsync(u, "expense", $"{me} đã xóa khoản \"{e.Title}\" {OrderMoney.Money(e.Amount)}", "Công nợ đã được tính lại",
                currentIds.Contains(u) ? $"expenses:{groupId}" : $"debts:{groupId}");
        return Ok(new { message = "Đã xóa" });
    }

    /// <summary>Kiểm tra dữ liệu, tính số tiền từng người chịu theo cách chia. Trả về câu lỗi (null nếu hợp lệ).</summary>
    /// <param name="allowedFormer">Người không còn trong nhóm nhưng đã có trong khoản này từ trước (khi sửa khoản cũ).</param>
    private async Task<string?> Apply(GroupExpense e, ExpenseRequest req, ISet<int> allowedFormer)
    {
        if (req.Type != ExpenseType.Expense && req.Type != ExpenseType.Income) return "Loại khoản không hợp lệ";
        if (string.IsNullOrWhiteSpace(req.Title)) return "Vui lòng nhập nội dung";
        if (req.Amount < 1000 || req.Amount > 1_000_000_000) return "Số tiền từ 1.000 ₫ đến 1 tỷ ₫";
        if (req.Amount % 1 != 0) return "Số tiền phải là số nguyên";
        if (!SplitMode.All.Contains(req.SplitMode)) return "Cách chia không hợp lệ";
        var memberIds = (await db.GroupMembers.Where(m => m.GroupId == e.GroupId).Select(m => m.UserId).ToListAsync()).Concat(allowedFormer).ToHashSet();
        var date = (req.Date ?? DateTime.Today).Date;
        if (date > DateTime.Today) return "Ngày không được ở tương lai";
        if (!memberIds.Contains(req.PaidById)) return "Người trả phải là thành viên nhóm";
        var shares = (req.Shares ?? []).GroupBy(s => s.UserId).Select(g => g.First()).ToList();
        if (shares.Count == 0) return "Chọn ít nhất một người cùng chịu";
        if (shares.Any(s => !memberIds.Contains(s.UserId))) return "Người cùng chịu phải là thành viên nhóm";

        var amount = req.Amount;
        List<decimal> parts;
        switch (req.SplitMode)
        {
            case SplitMode.Exact:
                if (shares.Any(s => s.Value < 0)) return "Số tiền từng người không được âm";
                if (shares.Sum(s => s.Value) != amount)
                    return $"Tổng số tiền từng người ({OrderMoney.Money(shares.Sum(s => s.Value))}) phải bằng {OrderMoney.Money(amount)}";
                parts = shares.Select(s => s.Value).ToList();
                break;
            case SplitMode.Percent:
                if (shares.Any(s => s.Value < 0)) return "Phần trăm không được âm";
                if (Math.Abs(shares.Sum(s => s.Value) - 100) > 0.01m) return $"Tổng phần trăm phải bằng 100% (đang là {shares.Sum(s => s.Value):0.##}%)";
                parts = Proportional(amount, shares.Select(s => s.Value).ToList());
                break;
            case SplitMode.Shares:
                if (shares.Any(s => s.Value <= 0)) return "Số phần của mỗi người phải lớn hơn 0";
                parts = Proportional(amount, shares.Select(s => s.Value).ToList());
                break;
            default:
                parts = GroupMoney.SplitEqual(amount, shares.Select(s => s.UserId).ToList()).Select(x => x.part).ToList();
                break;
        }

        e.Type = req.Type;
        e.Title = req.Title.Trim();
        e.Amount = amount;
        e.Category = string.IsNullOrWhiteSpace(req.Category) ? "Khác" : req.Category.Trim();
        e.PaidById = req.PaidById;
        e.Date = date;
        e.SplitMode = req.SplitMode;
        e.Note = string.IsNullOrWhiteSpace(req.Note) ? null : req.Note.Trim();
        for (var i = 0; i < shares.Count; i++)
            e.Shares.Add(new GroupExpenseShare { UserId = shares[i].UserId, Value = req.SplitMode == SplitMode.Equal ? 1 : shares[i].Value, Amount = parts[i] });
        return null;
    }

    /// <summary>Chia theo tỉ lệ, làm tròn đến đồng; phần lẻ dồn cho người có phần lớn nhất để tổng khớp.</summary>
    private static List<decimal> Proportional(decimal amount, List<decimal> weights)
    {
        var total = weights.Sum();
        var parts = weights.Select(w => Math.Floor(amount * w / total)).ToList();
        var rest = amount - parts.Sum();
        parts[weights.IndexOf(weights.Max())] += rest;
        return parts;
    }

    private async Task AfterChange(int groupId, GroupExpense e, string? notifyTitle)
    {
        await realtime.GroupChanged(groupId, "expense");
        if (notifyTitle != null)
        {
            var uid = User.GetUserId();
            foreach (var s in e.Shares.Where(s => s.UserId != uid))
                await notify.NotifyAsync(s.UserId, "expense", notifyTitle,
                    $"Phần của bạn: {OrderMoney.Money(s.Amount)} (tổng {OrderMoney.Money(e.Amount)})", $"expenses:{groupId}");
        }
        if (e.Type == ExpenseType.Expense)
        {
            await money.CheckBudgetsAsync(groupId, e.Date);
            foreach (var uid in e.Shares.Select(s => s.UserId).Distinct()) await money.CheckPersonalBudgetAsync(uid);
        }
    }

    private Task<bool> IsMember(int groupId)
    {
        var uid = User.GetUserId();
        return db.GroupMembers.AnyAsync(m => m.GroupId == groupId && m.UserId == uid);
    }

    /// <summary>Phải đang ở trong nhóm; người tạo, người trả, trưởng / phó nhóm được sửa, xóa.</summary>
    private async Task<bool> CanEdit(GroupExpense e)
    {
        var uid = User.GetUserId();
        var m = await db.GroupMembers.Include(x => x.Group).FirstOrDefaultAsync(x => x.GroupId == e.GroupId && x.UserId == uid);
        if (m == null) return false;
        return e.CreatedById == uid || e.PaidById == uid || m.IsCoAdmin || m.Group!.OwnerId == uid;
    }

    /// <summary>Nhóm có ngày kết thúc và đã qua: không ghi thêm khoản mới (trưởng / phó nhóm sửa thời gian để dùng tiếp).</summary>
    private async Task<string?> EndedMessage(int groupId)
    {
        var end = await db.Groups.Where(g => g.Id == groupId).Select(g => g.EndDate).FirstOrDefaultAsync();
        return end.HasValue && DateTime.Today > end.Value.Date
            ? $"Nhóm đã kết thúc ngày {end.Value:dd/MM/yyyy}. Trưởng hoặc phó nhóm sửa thời gian hoạt động để ghi tiếp"
            : null;
    }

    private Task<GroupExpense> Load(int id) => db.GroupExpenses.Include(e => e.PaidBy).Include(e => e.Shares).ThenInclude(s => s.User)
        .AsSplitQuery().FirstAsync(e => e.Id == id);

    private static object ToDto(GroupExpense e) => new
    {
        e.Id, e.Type, e.Title, e.Amount, e.Category, e.PaidById, paidByName = e.PaidBy?.FullName ?? "",
        e.Date, e.SplitMode, e.Note, e.ReceiptUrl, e.CreatedById, e.CreatedAt,
        shares = e.Shares.Select(s => new { s.UserId, name = s.User?.FullName ?? "", s.Value, s.Amount }),
    };
}
