using System.Globalization;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Services;

/// <summary>
/// Tính tiền của nhóm:
/// - Chi tiêu trong kỳ = đơn hàng của nhóm (không hủy / trả hàng) + khoản chi tự ghi.
/// - Công nợ (từ trước đến nay): ai đã trả hộ bao nhiêu, phải chịu bao nhiêu, đã trả nợ bao nhiêu.
/// - Gợi ý trả nợ ít lần chuyển khoản nhất.
/// </summary>
public class GroupMoney(AppDbContext db, NotificationService notify)
{
    /// <summary>Chi tiêu theo danh mục trong khoảng [from, to): đơn hàng (theo danh mục sản phẩm) + khoản chi tự ghi.</summary>
    public async Task<Dictionary<string, decimal>> SpendingByCategoryAsync(int groupId, DateTime from, DateTime to)
    {
        var items = await db.OrderItems
            .Where(i => i.Order!.GroupId == groupId && i.Order.Status != OrderStatus.Cancelled && i.Order.Status != OrderStatus.Returned
                        && i.Order.CreatedAt >= from && i.Order.CreatedAt < to)
            .Select(i => new { cat = i.Product!.Category!.Name, amount = i.UnitPrice * i.Quantity }).ToListAsync();
        var manual = await db.GroupExpenses
            .Where(e => e.GroupId == groupId && e.Type == ExpenseType.Expense && e.Date >= from && e.Date < to)
            .Select(e => new { cat = e.Category, amount = e.Amount }).ToListAsync();
        return items.Concat(manual).GroupBy(x => x.cat).ToDictionary(g => g.Key, g => g.Sum(x => x.amount));
    }

    public async Task<decimal> TotalSpendingAsync(int groupId, DateTime from, DateTime to) =>
        (await SpendingByCategoryAsync(groupId, from, to)).Values.Sum();

    public record Balance(int UserId, string Name, string? AvatarUrl, decimal Paid, decimal Owed, decimal SettledOut, decimal SettledIn, decimal Net);
    public record Transfer(int FromUserId, string FromName, int ToUserId, string ToName, decimal Amount);

    /// <summary>
    /// Công nợ từ trước đến nay. Net > 0: nhóm nợ người này (được nhận lại); Net &lt; 0: người này còn nợ.
    /// - Đơn hàng (trừ đơn trả bằng quỹ, đơn hủy / trả hàng): người đặt trả hộ, chia đều cho thành viên hiện tại.
    /// - Khoản chi tự ghi: người trả được cộng, từng người chịu phần của mình.
    /// - Khoản thu: người giữ tiền nợ lại từng người phần của họ.
    /// - Trả nợ đã xác nhận: người trả được cộng, người nhận bị trừ.
    /// </summary>
    public async Task<(List<Balance> balances, List<Transfer> transfers)> DebtsAsync(int groupId)
    {
        var members = await db.GroupMembers.Where(m => m.GroupId == groupId)
            .Select(m => new { m.UserId, m.User!.FullName, m.User.AvatarUrl, m.JoinedAt }).ToListAsync();
        var memberIds = members.Select(m => m.UserId).ToList();
        var joined = members.Select(m => (m.UserId, m.JoinedAt)).ToList();
        var paid = new Dictionary<int, decimal>();
        var owed = new Dictionary<int, decimal>();
        void Add(Dictionary<int, decimal> d, int id, decimal v) => d[id] = d.GetValueOrDefault(id) + v;

        var orders = await db.Orders.Where(o => o.GroupId == groupId && o.Status != OrderStatus.Cancelled
                                                && o.Status != OrderStatus.Returned && o.PaymentMethod != PaymentMethods.Fund)
            .Select(o => new { o.UserId, o.TotalAmount, o.CreatedAt }).ToListAsync();
        foreach (var o in orders)
        {
            Add(paid, o.UserId, o.TotalAmount);
            foreach (var (id, part) in SplitEqual(o.TotalAmount, MembersAt(joined, o.CreatedAt))) Add(owed, id, part);
        }

        var expenses = await db.GroupExpenses.Include(e => e.Shares).Where(e => e.GroupId == groupId).ToListAsync();
        foreach (var e in expenses)
        {
            var sign = e.Type == ExpenseType.Income ? -1 : 1; // khoản thu: ngược chiều khoản chi
            Add(paid, e.PaidById, sign * e.Amount);
            foreach (var s in e.Shares) Add(owed, s.UserId, sign * s.Amount);
        }

        var settled = await db.Settlements.Where(s => s.GroupId == groupId && s.Status == "Confirmed").ToListAsync();
        var outD = new Dictionary<int, decimal>();
        var inD = new Dictionary<int, decimal>();
        foreach (var s in settled) { Add(outD, s.FromUserId, s.Amount); Add(inD, s.ToUserId, s.Amount); }

        // Người đã rời nhóm nhưng còn dính khoản cũ vẫn được tính
        var ids = memberIds.Concat(paid.Keys).Concat(owed.Keys).Concat(outD.Keys).Concat(inD.Keys).Distinct().ToList();
        var names = await db.Users.Where(u => ids.Contains(u.Id)).ToDictionaryAsync(u => u.Id, u => new { u.FullName, u.AvatarUrl });
        var balances = ids.Select(id =>
        {
            var p = paid.GetValueOrDefault(id); var w = owed.GetValueOrDefault(id);
            var so = outD.GetValueOrDefault(id); var si = inD.GetValueOrDefault(id);
            return new Balance(id, names[id].FullName, names[id].AvatarUrl, p, w, so, si, p - w + so - si);
        }).Where(b => memberIds.Contains(b.UserId) || b.Net != 0).OrderByDescending(b => b.Net).ToList();

        // Gợi ý trả nợ: người nợ nhiều nhất trả cho người được nhận nhiều nhất, lặp đến hết (ít lần chuyển nhất)
        var transfers = new List<Transfer>();
        var cred = balances.Where(b => b.Net > 0).Select(b => (b.UserId, b.Name, amt: b.Net)).ToList();
        var debt = balances.Where(b => b.Net < 0).Select(b => (b.UserId, b.Name, amt: -b.Net)).ToList();
        int ci = 0, di = 0;
        cred = cred.OrderByDescending(x => x.amt).ToList();
        debt = debt.OrderByDescending(x => x.amt).ToList();
        while (ci < cred.Count && di < debt.Count)
        {
            var x = Math.Min(cred[ci].amt, debt[di].amt);
            if (x >= 1) transfers.Add(new Transfer(debt[di].UserId, debt[di].Name, cred[ci].UserId, cred[ci].Name, Math.Round(x)));
            cred[ci] = (cred[ci].UserId, cred[ci].Name, cred[ci].amt - x);
            debt[di] = (debt[di].UserId, debt[di].Name, debt[di].amt - x);
            if (cred[ci].amt < 1) ci++;
            if (debt[di].amt < 1) di++;
        }
        return (balances, transfers);
    }

    /// <summary>
    /// Ai cùng chịu một đơn hàng của nhóm: những thành viên đã ở trong nhóm lúc đặt đơn
    /// (người vào sau không phải chịu đơn cũ). Dữ liệu cũ không xác định được thì chia cho mọi thành viên.
    /// </summary>
    public static List<int> MembersAt(IEnumerable<(int id, DateTime joinedAt)> members, DateTime at)
    {
        var all = members.ToList();
        var then = all.Where(m => m.joinedAt <= at).Select(m => m.id).ToList();
        return then.Count > 0 ? then : all.Select(m => m.id).ToList();
    }

    /// <summary>Chia đều, phần lẻ (đồng) dồn cho người đầu tiên để tổng luôn khớp.</summary>
    public static List<(int id, decimal part)> SplitEqual(decimal amount, IList<int> ids)
    {
        if (ids.Count == 0) return [];
        var each = Math.Floor(amount / ids.Count);
        var rest = amount - each * ids.Count;
        return ids.Select((id, i) => (id, each + (i == 0 ? rest : 0))).ToList();
    }

    /// <summary>
    /// Kiểm tra ngân sách sau khi có khoản chi mới: tháng, tuần, từng danh mục.
    /// Mỗi mốc 80% / 100% chỉ báo một lần mỗi kỳ cho cả nhóm.
    /// </summary>
    public async Task CheckBudgetsAsync(int groupId)
    {
        var g = await db.Groups.FindAsync(groupId);
        if (g == null) return;
        var memberIds = await db.GroupMembers.Where(m => m.GroupId == groupId).Select(m => m.UserId).ToListAsync();
        var today = DateTime.Today;
        var monthStart = new DateTime(today.Year, today.Month, 1);
        var weekStart = today.AddDays(-(((int)today.DayOfWeek + 6) % 7)); // thứ Hai
        var byCat = await SpendingByCategoryAsync(groupId, monthStart, monthStart.AddMonths(1));
        var monthTotal = byCat.Values.Sum();
        var weekTotal = await TotalSpendingAsync(groupId, weekStart, weekStart.AddDays(7));
        var week = ISOWeek.GetWeekOfYear(today);

        var checks = new List<(string key, string label, decimal spent, decimal limit)>();
        if (g.MonthlyBudget > 0) checks.Add(($"month-{today:yyyy-MM}", $"ngân sách tháng {today:MM/yyyy}", monthTotal, g.MonthlyBudget));
        if (g.WeeklyBudget > 0) checks.Add(($"week-{today:yyyy}-{week}", $"ngân sách tuần này", weekTotal, g.WeeklyBudget));
        foreach (var cb in await db.GroupCategoryBudgets.Where(c => c.GroupId == groupId && c.MonthlyLimit > 0).ToListAsync())
            checks.Add(($"cat-{cb.Category}-{today:yyyy-MM}", $"ngân sách \"{cb.Category}\" tháng này", byCat.GetValueOrDefault(cb.Category), cb.MonthlyLimit));

        foreach (var (key, label, spent, limit) in checks)
        {
            var pct = spent / limit * 100;
            var level = pct >= 100 ? 100 : pct >= 80 ? 80 : 0;
            if (level == 0) continue;
            var fullKey = $"{key}-{level}";
            if (await db.GroupBudgetAlerts.AnyAsync(a => a.GroupId == groupId && a.Key == fullKey)) continue;
            db.GroupBudgetAlerts.Add(new GroupBudgetAlert { GroupId = groupId, Key = fullKey });
            try { await db.SaveChangesAsync(); }
            catch (DbUpdateException)
            {
                // Thao tác khác vừa báo mốc này rồi: bỏ bản ghi trùng để các lần lưu sau không lỗi theo
                foreach (var e in db.ChangeTracker.Entries<GroupBudgetAlert>().Where(e => e.State == EntityState.Added).ToList())
                    e.State = EntityState.Detached;
                continue;
            }
            var title = level >= 100 ? $"Nhóm {g.Name} đã vượt {label}" : $"Nhóm {g.Name} đã dùng {pct:0}% {label}";
            await notify.NotifyAsync(memberIds, "budget", title,
                $"Đã chi {OrderMoney.Money(spent)} / {OrderMoney.Money(limit)}", $"group:{groupId}");
        }
    }

    // ===================== Ngân sách cá nhân =====================

    public record PersonalSpending(decimal PersonalOrders, decimal GroupShare, decimal Total, List<(int groupId, string groupName, decimal amount)> ByGroup);

    /// <summary>
    /// Chi tiêu thật của một người trong khoảng [from, to):
    /// đơn cá nhân (không thuộc nhóm) + phần mình phải chịu trong các nhóm (đơn nhóm chia cho người có mặt lúc đặt, khoản chi tự ghi theo phần đã chia).
    /// Đơn trả bằng quỹ nhóm không tính (đã góp quỹ rồi).
    /// </summary>
    public async Task<PersonalSpending> PersonalSpendingAsync(int uid, DateTime from, DateTime to)
    {
        var personal = await db.Orders.Where(o => o.UserId == uid && o.GroupId == null && o.Status != OrderStatus.Cancelled
                                                  && o.Status != OrderStatus.Returned && o.CreatedAt >= from && o.CreatedAt < to)
            .SumAsync(o => (decimal?)o.TotalAmount) ?? 0;
        var groups = await db.GroupMembers.Where(m => m.UserId == uid).Select(m => new { m.GroupId, m.Group!.Name }).ToListAsync();
        var byGroup = new List<(int, string, decimal)>();
        foreach (var g in groups)
        {
            var joined = (await db.GroupMembers.Where(m => m.GroupId == g.GroupId).Select(m => new { m.UserId, m.JoinedAt }).ToListAsync())
                .Select(m => (m.UserId, m.JoinedAt)).ToList();
            var orders = await db.Orders.Where(o => o.GroupId == g.GroupId && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned
                                                    && o.PaymentMethod != PaymentMethods.Fund && o.CreatedAt >= from && o.CreatedAt < to)
                .Select(o => new { o.TotalAmount, o.CreatedAt }).ToListAsync();
            decimal mine = 0;
            foreach (var o in orders)
                mine += SplitEqual(o.TotalAmount, MembersAt(joined, o.CreatedAt)).Where(x => x.id == uid).Sum(x => x.part);
            mine += await db.GroupExpenseShares.Where(x => x.UserId == uid && x.Expense!.GroupId == g.GroupId && x.Expense.Type == ExpenseType.Expense
                                                          && x.Expense.Date >= from && x.Expense.Date < to)
                .SumAsync(x => (decimal?)x.Amount) ?? 0;
            if (mine > 0) byGroup.Add((g.GroupId, g.Name, mine));
        }
        var share = byGroup.Sum(x => x.Item3);
        return new PersonalSpending(personal, share, personal + share, byGroup);
    }

    /// <summary>Báo khi chi tiêu cá nhân tháng này chạm 80% / vượt 100% ngân sách cá nhân (mỗi mốc một lần mỗi tháng).</summary>
    public async Task CheckPersonalBudgetAsync(int uid)
    {
        var u = await db.Users.FindAsync(uid);
        if (u == null || u.PersonalMonthlyBudget <= 0) return;
        var start = new DateTime(DateTime.Today.Year, DateTime.Today.Month, 1);
        var spent = (await PersonalSpendingAsync(uid, start, start.AddMonths(1))).Total;
        var pct = spent / u.PersonalMonthlyBudget * 100;
        var level = pct >= 100 ? 100 : pct >= 80 ? 80 : 0;
        if (level == 0) return;
        var key = $"{start:yyyy-MM}-{level}";
        // Đã báo mốc này (hoặc mốc cao hơn) trong tháng thì thôi
        if (u.PersonalBudgetAlert != null && u.PersonalBudgetAlert.StartsWith($"{start:yyyy-MM}-")
            && int.Parse(u.PersonalBudgetAlert[8..]) >= level) return;
        u.PersonalBudgetAlert = key;
        await db.SaveChangesAsync();
        await notify.NotifyAsync(uid, "budget",
            level >= 100 ? "Bạn đã vượt ngân sách cá nhân tháng này" : $"Bạn đã dùng {pct:0}% ngân sách cá nhân tháng này",
            $"Đã chi {OrderMoney.Money(spent)} / {OrderMoney.Money(u.PersonalMonthlyBudget)}", "budget");
    }

    // ===================== Thống kê theo kỳ =====================

    public record StatPoint(string Label, DateTime From, decimal Income, decimal Expense);

    /// <summary>
    /// Thu / chi của nhóm theo từng ngày (trong tháng), tuần (8 tuần gần nhất), tháng (12 tháng trong năm), năm (5 năm gần nhất).
    /// Chi = đơn hàng của nhóm + khoản chi tự ghi. Thu = khoản thu tự ghi + tiền nạp quỹ.
    /// </summary>
    public async Task<List<StatPoint>> SeriesAsync(int groupId, string period, int year, int month)
    {
        var buckets = new List<(string label, DateTime from, DateTime to)>();
        switch (period)
        {
            case "day":
                var m0 = new DateTime(year, month, 1);
                for (var d = m0; d < m0.AddMonths(1); d = d.AddDays(1)) buckets.Add((d.Day.ToString(), d, d.AddDays(1)));
                break;
            case "week":
                var endRef = new DateTime(year, month, 1).AddMonths(1).AddDays(-1);
                if (endRef > DateTime.Today) endRef = DateTime.Today;
                var w = endRef.AddDays(-(((int)endRef.DayOfWeek + 6) % 7));
                for (var i = 7; i >= 0; i--) { var f = w.AddDays(-7 * i); buckets.Add(($"{f:dd/MM}", f, f.AddDays(7))); }
                break;
            case "year":
                for (var y = year - 4; y <= year; y++) buckets.Add((y.ToString(), new DateTime(y, 1, 1), new DateTime(y + 1, 1, 1)));
                break;
            default: // month
                for (var mm = 1; mm <= 12; mm++) buckets.Add(($"T{mm}", new DateTime(year, mm, 1), new DateTime(year, mm, 1).AddMonths(1)));
                break;
        }
        var from = buckets[0].from; var to = buckets[^1].to;
        var orders = await db.Orders.Where(o => o.GroupId == groupId && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned
                                                && o.CreatedAt >= from && o.CreatedAt < to)
            .Select(o => new { at = o.CreatedAt, amount = o.TotalAmount }).ToListAsync();
        var exp = await db.GroupExpenses.Where(e => e.GroupId == groupId && e.Date >= from && e.Date < to)
            .Select(e => new { at = e.Date, amount = e.Amount, income = e.Type == ExpenseType.Income }).ToListAsync();
        var topups = await db.GroupFundTransactions.Where(t => t.GroupId == groupId && t.Type == FundTxType.TopUp && t.Status == "Completed"
                                                               && t.CompletedAt >= from && t.CompletedAt < to)
            .Select(t => new { at = t.CompletedAt!.Value, amount = t.Amount }).ToListAsync();
        return buckets.Select(b => new StatPoint(b.label, b.from,
            exp.Where(e => e.income && e.at >= b.from && e.at < b.to).Sum(e => e.amount) + topups.Where(t => t.at >= b.from && t.at < b.to).Sum(t => t.amount),
            orders.Where(o => o.at >= b.from && o.at < b.to).Sum(o => o.amount) + exp.Where(e => !e.income && e.at >= b.from && e.at < b.to).Sum(e => e.amount)))
            .ToList();
    }
}
