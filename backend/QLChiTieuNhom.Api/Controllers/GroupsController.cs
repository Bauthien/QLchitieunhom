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
/// [MEMBER] Nhóm chi tiêu: tạo nhóm, tham gia bằng mã mời / được bạn thêm vào, thống kê chi tiêu,
/// phó nhóm, ảnh nhóm, thời gian hoạt động, ngân sách tháng / tuần / danh mục, nhật ký hoạt động.
/// Chi tiêu nhóm = đơn hàng của nhóm (không hủy / trả hàng) + khoản chi tự ghi.
/// Quyền: trưởng nhóm làm được tất cả; phó nhóm sửa nhóm, ngân sách, ảnh, thêm / xóa thành viên thường.
/// </summary>
[ApiController]
[Route("api/groups")]
[Authorize]
public class GroupsController(AppDbContext db, RealtimeNotifier realtime, NotificationService notify,
    FileStorageService files, GroupMoney money) : ControllerBase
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
                g.Id, g.Name, g.Description, g.InviteCode, g.MonthlyBudget, g.FundBalance, g.OwnerId, g.AvatarUrl, g.StartDate, g.EndDate,
                ownerName = g.Owner!.FullName,
                memberCount = g.Members.Count,
                spentThisMonth = (g.Orders.Where(o => o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned && o.CreatedAt >= monthStart)
                                      .Sum(o => (decimal?)o.TotalAmount) ?? 0)
                                 + (db.GroupExpenses.Where(e => e.GroupId == g.Id && e.Type == ExpenseType.Expense && e.Date >= monthStart)
                                      .Sum(e => (decimal?)e.Amount) ?? 0),
                isOwner = g.OwnerId == uid,
            }).ToListAsync();
        return Ok(list);
    }

    [HttpPost]
    public async Task<IActionResult> Create(CreateGroupRequest req)
    {
        var error = Validate(req.MonthlyBudget, req.WeeklyBudget, req.StartDate, req.EndDate);
        if (error != null) return BadRequest(new { message = error });
        var uid = User.GetUserId();
        var code = await NewInviteCodeAsync();

        var g = new Group
        {
            Name = req.Name.Trim(), Description = req.Description, MonthlyBudget = req.MonthlyBudget, WeeklyBudget = req.WeeklyBudget,
            StartDate = req.StartDate?.Date, EndDate = req.EndDate?.Date, OwnerId = uid, InviteCode = code,
        };
        g.Members.Add(new GroupMember { UserId = uid });
        GroupMembership.Join(db, g, uid);
        db.Groups.Add(g);
        await db.SaveChangesAsync();
        GroupLog.Add(db, g.Id, uid, "đã tạo nhóm");
        await db.SaveChangesAsync();
        return Ok(new { g.Id, g.InviteCode });
    }

    [HttpPost("join")]
    public async Task<IActionResult> Join(JoinGroupRequest req)
    {
        var uid = User.GetUserId();
        var g = await db.Groups.Include(x => x.Members).FirstOrDefaultAsync(x => x.InviteCode == req.InviteCode.Trim().ToUpper());
        if (g == null) return NotFound(new { message = "Mã mời không đúng" });
        if (g.Members.Any(m => m.UserId == uid)) return Conflict(new { message = "Bạn đã ở trong nhóm này" });
        db.GroupMembers.Add(new GroupMember { GroupId = g.Id, UserId = uid });
        GroupMembership.Join(db, g.Id, uid);
        GroupLog.Add(db, g.Id, uid, "đã tham gia nhóm bằng mã mời");
        await db.SaveChangesAsync();
        var me = await db.Users.FindAsync(uid);
        await notify.NotifyAsync(g.Members.Where(m => m.UserId != uid && (m.UserId == g.OwnerId || m.IsCoAdmin)).Select(m => m.UserId),
            "group", $"{me!.FullName} đã tham gia nhóm {g.Name}", null, $"group:{g.Id}");
        await realtime.GroupChanged(g.Id, "members");
        return Ok(new { g.Id, g.Name });
    }

    /// <summary>Chi tiết nhóm + thống kê tháng: tổng chi, theo thành viên, theo danh mục, 6 tháng, ngân sách tháng / tuần / danh mục.</summary>
    [HttpGet("{id:int}")]
    public async Task<IActionResult> Detail(int id, int? month, int? year)
    {
        var uid = User.GetUserId();
        var g = await db.Groups.Include(x => x.Owner).Include(x => x.Members).ThenInclude(m => m.User)
            .FirstOrDefaultAsync(x => x.Id == id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        var meMember = g.Members.FirstOrDefault(m => m.UserId == uid);
        if (meMember == null) return Forbid();

        var start = new DateTime(year ?? DateTime.Today.Year, month ?? DateTime.Today.Month, 1);
        var end = start.AddMonths(1);
        var memberIds = g.Members.Select(m => m.UserId).ToList();

        var orders = await db.Orders.Include(o => o.User).Include(o => o.Items)
            .Where(o => o.GroupId == id && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned && o.CreatedAt >= start && o.CreatedAt < end)
            .OrderByDescending(o => o.CreatedAt).AsSplitQuery().ToListAsync();
        var expenses = await db.GroupExpenses.Include(e => e.Shares)
            .Where(e => e.GroupId == id && e.Date >= start && e.Date < end).ToListAsync();
        var spendExpenses = expenses.Where(e => e.Type == ExpenseType.Expense).ToList();

        var byCat = await money.SpendingByCategoryAsync(id, start, end);
        var total = byCat.Values.Sum();
        var share = memberIds.Count == 0 ? 0 : Math.Round(total / memberIds.Count);

        // Trong tháng: ai đã bỏ tiền ra (trả hộ + tiền góp quỹ đã được dùng), phải chịu bao nhiêu
        var ledger = await money.LedgerAsync(id, start, end);
        var (paid, owed, fundUsed, incomeHeld, _) = ledger;

        // Công nợ hiện tại (từ trước đến nay, đã trừ các lần trả nợ đã xác nhận): trả xong thì về 0
        var (debtBalances, debtTransfers) = await money.DebtsAsync(id);
        var members = g.Members.Select(m => new
        {
            m.UserId, name = m.User!.FullName, email = m.User.Email, avatarUrl = m.User.AvatarUrl, m.JoinedAt,
            isOwner = m.UserId == g.OwnerId, m.IsCoAdmin,
            paid = paid.GetValueOrDefault(m.UserId) - fundUsed.GetValueOrDefault(m.UserId),
            fundUsed = fundUsed.GetValueOrDefault(m.UserId),
            orderCount = orders.Count(o => o.UserId == m.UserId && o.PaymentMethod != PaymentMethods.Fund) + spendExpenses.Count(e => e.PaidById == m.UserId),
            debtNet = debtBalances.FirstOrDefault(b => b.UserId == m.UserId)?.Net ?? 0,
            incomeHeld = incomeHeld.GetValueOrDefault(m.UserId),
            balance = ledger.Net(m.UserId), // tính cả tiền góp quỹ đã dùng; > 0: được nhận lại, < 0: cần đóng thêm
        }).OrderByDescending(x => x.paid).ToList();

        // 6 tháng gần nhất (đơn hàng + khoản chi tự ghi)
        var from6 = start.AddMonths(-5);
        var rawOrders = await db.Orders.Where(o => o.GroupId == id && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned && o.CreatedAt >= from6 && o.CreatedAt < end)
            .GroupBy(o => new { o.CreatedAt.Year, o.CreatedAt.Month })
            .Select(x => new { x.Key.Year, x.Key.Month, total = x.Sum(o => o.TotalAmount) }).ToListAsync();
        var rawExp = await db.GroupExpenses.Where(e => e.GroupId == id && e.Type == ExpenseType.Expense && e.Date >= from6 && e.Date < end)
            .GroupBy(e => new { e.Date.Year, e.Date.Month })
            .Select(x => new { x.Key.Year, x.Key.Month, total = x.Sum(e => e.Amount) }).ToListAsync();
        var monthly = Enumerable.Range(0, 6).Select(i => from6.AddMonths(i)).Select(d => new
        {
            year = d.Year, month = d.Month,
            total = (rawOrders.FirstOrDefault(r => r.Year == d.Year && r.Month == d.Month)?.total ?? 0)
                    + (rawExp.FirstOrDefault(r => r.Year == d.Year && r.Month == d.Month)?.total ?? 0),
        });

        // Tuần hiện tại (thứ Hai -> Chủ nhật)
        var today = DateTime.Today;
        var weekStart = today.AddDays(-(((int)today.DayOfWeek + 6) % 7));
        var weekSpent = g.WeeklyBudget > 0 ? await money.TotalSpendingAsync(id, weekStart, weekStart.AddDays(7)) : 0;

        var catBudgets = await db.GroupCategoryBudgets.Where(c => c.GroupId == id).OrderBy(c => c.Category).ToListAsync();

        // Công nợ của chính mình (tính từ trước đến nay) và số khoản trả nợ đang chờ mình xác nhận
        var myNet = debtBalances.FirstOrDefault(b => b.UserId == uid)?.Net ?? 0;
        var pendingForMe = await db.Settlements.CountAsync(s => s.GroupId == id && s.ToUserId == uid && s.Status == "Pending");
        var myTransfers = debtTransfers.Where(t => t.FromUserId == uid || t.ToUserId == uid)
            .Select(t => new { t.FromUserId, t.FromName, t.ToUserId, t.ToName, t.Amount }).ToList();

        return Ok(new
        {
            g.Id, g.Name, g.Description, g.InviteCode, g.MonthlyBudget, g.WeeklyBudget, g.FundBalance, g.OwnerId, g.AvatarUrl,
            g.StartDate, g.EndDate, ownerName = g.Owner!.FullName,
            myNet, pendingForMe, myTransfers,
            monthly,
            isOwner = g.OwnerId == uid,
            canManage = g.OwnerId == uid || meMember.IsCoAdmin,
            month = start.Month, year = start.Year,
            totalSpent = total,
            totalIncome = expenses.Where(e => e.Type == ExpenseType.Income).Sum(e => e.Amount),
            sharePerMember = share,
            weekSpent,
            members,
            byCategory = byCat.Select(x => new { category = x.Key, amount = x.Value }).OrderByDescending(x => x.amount),
            categoryBudgets = catBudgets.Select(c => new { c.Category, c.MonthlyLimit, spent = byCat.GetValueOrDefault(c.Category) }),
            orders = orders.Select(o => OrderDto.From(o, withItems: false)),
        });
    }

    /// <summary>Trưởng nhóm / phó nhóm sửa tên, mô tả, ngân sách tháng / tuần, thời gian hoạt động.</summary>
    [HttpPut("{id:int}")]
    public async Task<IActionResult> Update(int id, UpdateGroupRequest req)
    {
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (!await CanManage(id)) return StatusCode(403, new { message = "Chỉ trưởng nhóm hoặc phó nhóm được sửa thông tin nhóm" });
        var error = Validate(req.MonthlyBudget, req.WeeklyBudget, req.StartDate, req.EndDate);
        if (error != null) return BadRequest(new { message = error });
        var changes = new List<string>();
        if (g.MonthlyBudget != req.MonthlyBudget) changes.Add($"ngân sách tháng {OrderMoney.Money(g.MonthlyBudget)} → {OrderMoney.Money(req.MonthlyBudget)}");
        if (g.WeeklyBudget != req.WeeklyBudget) changes.Add($"ngân sách tuần → {OrderMoney.Money(req.WeeklyBudget)}");
        if (g.Name != req.Name.Trim()) changes.Add($"tên nhóm → \"{req.Name.Trim()}\"");
        g.Name = req.Name.Trim();
        g.Description = string.IsNullOrWhiteSpace(req.Description) ? null : req.Description.Trim();
        g.MonthlyBudget = req.MonthlyBudget;
        g.WeeklyBudget = req.WeeklyBudget;
        g.StartDate = req.StartDate?.Date;
        g.EndDate = req.EndDate?.Date;
        GroupLog.Add(db, id, User.GetUserId(), changes.Count > 0 ? "đã sửa " + string.Join(", ", changes) : "đã sửa thông tin nhóm");
        await db.SaveChangesAsync();
        await realtime.GroupChanged(g.Id, "updated");
        await money.CheckBudgetsAsync(id); // hạ ngân sách có thể làm vượt mốc
        return Ok(new { g.Id, g.Name, g.Description, g.MonthlyBudget, g.WeeklyBudget, g.StartDate, g.EndDate });
    }

    /// <summary>Đổi ảnh nhóm (trưởng / phó nhóm).</summary>
    [HttpPost("{id:int}/avatar")]
    public async Task<IActionResult> UpdateAvatar(int id, IFormFile? image)
    {
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (!await CanManage(id)) return StatusCode(403, new { message = "Chỉ trưởng nhóm hoặc phó nhóm được đổi ảnh nhóm" });
        if (image == null) return BadRequest(new { message = "Vui lòng chọn ảnh" });
        var url = await files.SaveImageAsync(image, "groups");
        files.Delete(g.AvatarUrl);
        g.AvatarUrl = url;
        GroupLog.Add(db, id, User.GetUserId(), "đã đổi ảnh nhóm");
        await db.SaveChangesAsync();
        await realtime.GroupChanged(id, "updated");
        return Ok(new { g.AvatarUrl });
    }

    /// <summary>Ngân sách từng danh mục mỗi tháng (thay cả danh sách). Hạn mức 0 = bỏ.</summary>
    [HttpPut("{id:int}/category-budgets")]
    public async Task<IActionResult> SetCategoryBudgets(int id, List<CategoryBudgetItem> items)
    {
        if (!await CanManage(id)) return StatusCode(403, new { message = "Chỉ trưởng nhóm hoặc phó nhóm được đặt ngân sách" });
        if (items.Any(i => i.MonthlyLimit < 0 || string.IsNullOrWhiteSpace(i.Category))) return BadRequest(new { message = "Ngân sách danh mục không hợp lệ" });
        db.GroupCategoryBudgets.RemoveRange(db.GroupCategoryBudgets.Where(c => c.GroupId == id));
        foreach (var i in items.Where(i => i.MonthlyLimit > 0).GroupBy(i => i.Category.Trim()).Select(x => x.Last()))
            db.GroupCategoryBudgets.Add(new GroupCategoryBudget { GroupId = id, Category = i.Category.Trim(), MonthlyLimit = i.MonthlyLimit });
        GroupLog.Add(db, id, User.GetUserId(), "đã cập nhật ngân sách theo danh mục");
        await db.SaveChangesAsync();
        await realtime.GroupChanged(id, "updated");
        await money.CheckBudgetsAsync(id);
        return Ok(new { message = "Đã lưu ngân sách danh mục" });
    }

    /// <summary>Trưởng nhóm phong / bỏ phó nhóm.</summary>
    [HttpPut("{id:int}/members/{userId:int}/coadmin")]
    public async Task<IActionResult> SetCoAdmin(int id, int userId, SetCoAdminRequest req)
    {
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.OwnerId != User.GetUserId()) return StatusCode(403, new { message = "Chỉ trưởng nhóm được chọn phó nhóm" });
        var m = await db.GroupMembers.Include(x => x.User).FirstOrDefaultAsync(x => x.GroupId == id && x.UserId == userId);
        if (m == null) return NotFound(new { message = "Thành viên không tồn tại" });
        if (userId == g.OwnerId) return BadRequest(new { message = "Trưởng nhóm không cần làm phó nhóm" });
        m.IsCoAdmin = req.IsCoAdmin;
        GroupLog.Add(db, id, User.GetUserId(), req.IsCoAdmin ? $"đã chọn {m.User!.FullName} làm phó nhóm" : $"đã bỏ quyền phó nhóm của {m.User!.FullName}");
        await db.SaveChangesAsync();
        await notify.NotifyAsync(userId, "group", req.IsCoAdmin ? $"Bạn là phó nhóm {g.Name}" : $"Bạn không còn là phó nhóm {g.Name}", null, $"group:{id}");
        await realtime.GroupChanged(id, "members");
        return Ok(new { message = req.IsCoAdmin ? "Đã chọn làm phó nhóm" : "Đã bỏ quyền phó nhóm" });
    }

    /// <summary>Nhật ký hoạt động nhóm, mới nhất trước.</summary>
    [HttpGet("{id:int}/activities")]
    public async Task<IActionResult> Activities(int id, int? userId, int page = 1, int pageSize = 20)
    {
        var uid = User.GetUserId();
        if (!await db.GroupMembers.AnyAsync(m => m.GroupId == id && m.UserId == uid))
            return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        var q = db.GroupActivities.Where(a => a.GroupId == id && (userId == null || a.UserId == userId)).OrderByDescending(a => a.CreatedAt).ThenByDescending(a => a.Id)
            .Select(a => new { a.Id, a.UserId, userName = a.User != null ? a.User.FullName : "Hệ thống", avatarUrl = a.User != null ? a.User.AvatarUrl : null, a.Action, a.CreatedAt });
        var paged = await q.ToPagedAsync(page, pageSize);
        return Ok(paged);
    }

    /// <summary>
    /// Thống kê thu / chi theo kỳ: day (từng ngày trong tháng), week (8 tuần gần nhất), month (12 tháng của năm), year (5 năm gần nhất).
    /// Kèm tổng thu, tổng chi, chi theo danh mục và theo thành viên trong cả khoảng.
    /// </summary>
    [HttpGet("{id:int}/stats")]
    public async Task<IActionResult> Stats(int id, string period = "month", int? year = null, int? month = null)
    {
        var uid = User.GetUserId();
        if (!await db.GroupMembers.AnyAsync(m => m.GroupId == id && m.UserId == uid))
            return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        if (period is not ("day" or "week" or "month" or "year")) return BadRequest(new { message = "Kỳ thống kê không hợp lệ" });
        var series = await money.SeriesAsync(id, period, year ?? DateTime.Today.Year, month ?? DateTime.Today.Month);
        var from = series[0].From;
        var to = period switch
        {
            "day" => from.AddMonths(1), "week" => series[^1].From.AddDays(7),
            "year" => series[^1].From.AddYears(1), _ => from.AddYears(1),
        };
        var byCat = await money.SpendingByCategoryAsync(id, from, to);
        // Ai đã trả hộ bao nhiêu trong khoảng: đơn, khoản chi, tiền góp quỹ đã dùng (cùng cách tính với trang Công nợ)
        var ledger = await money.LedgerAsync(id, from, to);
        var ids = ledger.Paid.Where(x => x.Value > 0).Select(x => x.Key).ToList();
        var names = await db.Users.Where(u => ids.Contains(u.Id)).ToDictionaryAsync(u => u.Id, u => u.FullName);
        return Ok(new
        {
            period, from, to,
            totalIncome = series.Sum(p => p.Income),
            totalExpense = series.Sum(p => p.Expense),
            series = series.Select(p => new { label = p.Label, from = p.From, income = p.Income, expense = p.Expense }),
            byCategory = byCat.Select(x => new { category = x.Key, amount = x.Value }).OrderByDescending(x => x.amount),
            byMember = ids.Select(u => new
            {
                userId = u, name = names[u],
                paid = ledger.Paid.GetValueOrDefault(u),
            }).OrderByDescending(x => x.paid),
        });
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
        if (ids.Except(friendIds).Any()) return BadRequest(new { message = "Chỉ thêm được người đã là bạn bè của bạn" });

        var already = g.Members.Select(m => m.UserId).ToHashSet();
        var toAdd = await db.Users.Where(u => ids.Contains(u.Id) && !already.Contains(u.Id) && !u.IsLocked).ToListAsync();
        if (toAdd.Count == 0) return BadRequest(new { message = "Những người này đã ở trong nhóm" });
        foreach (var u in toAdd)
        {
            g.Members.Add(new GroupMember { UserId = u.Id });
            GroupMembership.Join(db, g.Id, u.Id);
        }
        GroupLog.Add(db, id, uid, $"đã thêm {string.Join(", ", toAdd.Select(u => u.FullName))} vào nhóm");
        await db.SaveChangesAsync();

        var me = await db.Users.FindAsync(uid);
        await notify.NotifyAsync(toAdd.Select(u => u.Id), "group", $"{me!.FullName} đã thêm bạn vào nhóm {g.Name}", null, $"group:{g.Id}");
        await realtime.AddedToGroup(toAdd.Select(u => u.Id), g.Id, g.Name, me.FullName);
        await realtime.GroupChanged(g.Id, "members");
        return Ok(new { message = $"Đã thêm {string.Join(", ", toAdd.Select(u => u.FullName))} vào nhóm", added = toAdd.Count });
    }

    [HttpPost("{id:int}/leave")]
    public async Task<IActionResult> Leave(int id)
    {
        var uid = User.GetUserId();
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.OwnerId == uid) return BadRequest(new { message = "Trưởng nhóm không thể rời nhóm. Hãy chuyển quyền trưởng nhóm cho người khác trước" });
        var m = await db.GroupMembers.FindAsync(id, uid);
        if (m == null) return NotFound(new { message = "Bạn không ở trong nhóm" });
        db.GroupMembers.Remove(m);
        await GroupMembership.LeaveAsync(db, id, uid); // công nợ cũ vẫn giữ theo đúng người
        GroupLog.Add(db, id, uid, "đã rời nhóm");
        await db.SaveChangesAsync();
        await realtime.GroupChanged(id, "members");
        return Ok(new { message = "Đã rời nhóm" });
    }

    /// <summary>Trưởng nhóm xóa được mọi thành viên; phó nhóm chỉ xóa được thành viên thường.</summary>
    [HttpDelete("{id:int}/members/{userId:int}")]
    public async Task<IActionResult> RemoveMember(int id, int userId)
    {
        var uid = User.GetUserId();
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        var me = await db.GroupMembers.FindAsync(id, uid);
        var isOwner = g.OwnerId == uid;
        if (!isOwner && me?.IsCoAdmin != true) return StatusCode(403, new { message = "Chỉ trưởng nhóm hoặc phó nhóm được xóa thành viên" });
        if (userId == g.OwnerId) return BadRequest(new { message = "Không thể xóa trưởng nhóm" });
        var m = await db.GroupMembers.Include(x => x.User).FirstOrDefaultAsync(x => x.GroupId == id && x.UserId == userId);
        if (m == null) return NotFound(new { message = "Thành viên không tồn tại" });
        if (!isOwner && m.IsCoAdmin) return StatusCode(403, new { message = "Phó nhóm không xóa được phó nhóm khác" });
        db.GroupMembers.Remove(m);
        await GroupMembership.LeaveAsync(db, id, userId); // công nợ cũ vẫn giữ theo đúng người
        g.InviteCode = await NewInviteCodeAsync(); // đổi mã mời để người bị xóa không tự vào lại bằng mã cũ
        GroupLog.Add(db, id, uid, $"đã xóa {m.User!.FullName} khỏi nhóm (mã mời đã được đổi)");
        await db.SaveChangesAsync();
        await notify.NotifyAsync(userId, "group", $"Bạn đã bị xóa khỏi nhóm {g.Name}", "Công nợ cũ (nếu có) vẫn xem và tất toán được trong mục Nhóm", $"debts:{id}");
        await realtime.GroupChanged(id, "members");
        return Ok(new { message = "Đã xóa thành viên khỏi nhóm" });
    }

    [HttpDelete("{id:int}")]
    public async Task<IActionResult> Delete(int id)
    {
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.OwnerId != User.GetUserId()) return StatusCode(403, new { message = "Chỉ trưởng nhóm được xóa nhóm" });
        if (g.FundBalance > 0) return BadRequest(new { message = $"Quỹ nhóm còn {OrderMoney.Money(g.FundBalance)}. Vào trang Quỹ, bấm \"Trả lại quỹ cho thành viên\" trước khi xóa nhóm" });
        // Còn công nợ / khoản trả nợ chờ xác nhận mà xóa nhóm thì mất hết sổ nợ
        var (balances, _) = await money.DebtsAsync(id);
        var owing = balances.Where(b => Math.Abs(b.Net) >= 1).ToList();
        if (owing.Count > 0)
            return BadRequest(new { message = $"Nhóm còn công nợ chưa thanh toán ({string.Join(", ", owing.Select(b => $"{b.Name} {(b.Net > 0 ? "được nhận" : "nợ")} {OrderMoney.Money(Math.Abs(b.Net))}"))}). Hãy thanh toán xong trước khi xóa nhóm" });
        if (await db.Settlements.AnyAsync(s => s.GroupId == id && s.Status == "Pending"))
            return BadRequest(new { message = "Còn khoản trả nợ đang chờ xác nhận, hãy xác nhận hoặc từ chối trước khi xóa nhóm" });
        files.Delete(g.AvatarUrl);
        // Đơn của nhóm vẫn giữ (chứng từ) nhưng ghi lại tên nhóm, để không bị tính thành chi tiêu cá nhân của người đặt
        var groupName = g.Name;
        await db.Orders.Where(o => o.GroupId == id).ExecuteUpdateAsync(s => s.SetProperty(o => o.FormerGroupName, groupName));
        db.Groups.Remove(g);
        await db.SaveChangesAsync();
        return Ok(new { message = "Đã xóa nhóm" });
    }

    private async Task<string> NewInviteCodeAsync()
    {
        string code;
        do { code = Convert.ToHexString(Guid.NewGuid().ToByteArray())[..6]; }
        while (await db.Groups.AnyAsync(g => g.InviteCode == code));
        return code;
    }

    /// <summary>Đổi mã mời (trưởng / phó nhóm): mã cũ hết dùng được, người đã bị xóa không tự vào lại bằng mã cũ.</summary>
    [HttpPost("{id:int}/invite-code")]
    public async Task<IActionResult> RenewInviteCode(int id)
    {
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (!await CanManage(id)) return StatusCode(403, new { message = "Chỉ trưởng nhóm hoặc phó nhóm được đổi mã mời" });
        g.InviteCode = await NewInviteCodeAsync();
        GroupLog.Add(db, id, User.GetUserId(), "đã đổi mã mời");
        await db.SaveChangesAsync();
        await realtime.GroupChanged(id, "updated");
        return Ok(new { g.InviteCode });
    }

    /// <summary>Trưởng nhóm chuyển quyền trưởng nhóm cho thành viên khác; trưởng nhóm cũ thành phó nhóm (sau đó rời nhóm được).</summary>
    [HttpPut("{id:int}/owner/{userId:int}")]
    public async Task<IActionResult> TransferOwner(int id, int userId)
    {
        var uid = User.GetUserId();
        var g = await db.Groups.FindAsync(id);
        if (g == null) return NotFound(new { message = "Không tìm thấy nhóm" });
        if (g.OwnerId != uid) return StatusCode(403, new { message = "Chỉ trưởng nhóm được chuyển quyền" });
        if (userId == uid) return BadRequest(new { message = "Bạn đang là trưởng nhóm" });
        var target = await db.GroupMembers.Include(m => m.User).FirstOrDefaultAsync(m => m.GroupId == id && m.UserId == userId);
        if (target == null) return BadRequest(new { message = "Người này không ở trong nhóm" });
        var me = await db.GroupMembers.FindAsync(id, uid);
        g.OwnerId = userId;
        target.IsCoAdmin = false;
        if (me != null) me.IsCoAdmin = true;
        GroupLog.Add(db, id, uid, $"đã chuyển quyền trưởng nhóm cho {target.User!.FullName}");
        await db.SaveChangesAsync();
        await notify.NotifyAsync(userId, "group", $"Bạn là trưởng nhóm {g.Name}", null, $"group:{id}");
        await realtime.GroupChanged(id, "members");
        return Ok(new { message = $"{target.User.FullName} là trưởng nhóm mới. Bạn là phó nhóm" });
    }

    /// <summary>Nhóm mình đã rời / bị xóa nhưng còn công nợ hoặc khoản trả nợ đang chờ: để vào trả / nhận nốt.</summary>
    [HttpGet("former")]
    public async Task<IActionResult> Former()
    {
        var uid = User.GetUserId();
        var ids = await db.GroupMemberPeriods.Where(p => p.UserId == uid && !db.GroupMembers.Any(m => m.GroupId == p.GroupId && m.UserId == uid))
            .Select(p => p.GroupId).Distinct().ToListAsync();
        var list = new List<object>();
        foreach (var gid in ids)
        {
            var (balances, _) = await money.DebtsAsync(gid);
            var net = balances.FirstOrDefault(b => b.UserId == uid)?.Net ?? 0;
            var pending = await db.Settlements.CountAsync(s => s.GroupId == gid && s.Status == "Pending" && (s.FromUserId == uid || s.ToUserId == uid));
            if (Math.Abs(net) < 1 && pending == 0) continue;
            var name = await db.Groups.Where(g => g.Id == gid).Select(g => g.Name).FirstAsync();
            list.Add(new { id = gid, name, net, pending });
        }
        return Ok(list);
    }

    private async Task<bool> CanManage(int groupId)
    {
        var uid = User.GetUserId();
        return await db.GroupMembers.AnyAsync(m => m.GroupId == groupId && m.UserId == uid && (m.IsCoAdmin || m.Group!.OwnerId == uid));
    }

    private static string? Validate(decimal monthly, decimal weekly, DateTime? start, DateTime? end)
    {
        if (monthly < 0 || weekly < 0) return "Ngân sách không hợp lệ";
        if (start.HasValue && end.HasValue && end.Value.Date < start.Value.Date) return "Ngày kết thúc phải sau ngày bắt đầu";
        return null;
    }
}
