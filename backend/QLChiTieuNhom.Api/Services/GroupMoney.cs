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
            .Select(m => new { m.UserId, m.User!.FullName, m.User.AvatarUrl }).ToListAsync();
        var memberIds = members.Select(m => m.UserId).ToList();
        var paid = new Dictionary<int, decimal>();
        var owed = new Dictionary<int, decimal>();
        void Add(Dictionary<int, decimal> d, int id, decimal v) => d[id] = d.GetValueOrDefault(id) + v;

        var orders = await db.Orders.Where(o => o.GroupId == groupId && o.Status != OrderStatus.Cancelled
                                                && o.Status != OrderStatus.Returned && o.PaymentMethod != PaymentMethods.Fund)
            .Select(o => new { o.UserId, o.TotalAmount }).ToListAsync();
        foreach (var o in orders)
        {
            Add(paid, o.UserId, o.TotalAmount);
            foreach (var (id, part) in SplitEqual(o.TotalAmount, memberIds)) Add(owed, id, part);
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
}
