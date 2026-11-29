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

    /// <param name="IsMember">false: đã rời / bị xóa khỏi nhóm nhưng còn công nợ cũ.</param>
    /// <param name="Paid">Đã trả hộ (đơn, khoản chi, tiền góp quỹ đã dùng).</param>
    /// <param name="Owed">Phần chi phải chịu.</param>
    /// <param name="IncomeHeld">Tiền thu mình đang giữ (bán ve chai...), phải chia lại cho mọi người.</param>
    /// <param name="IncomeShare">Phần tiền thu mình được chia.</param>
    public record Balance(int UserId, string Name, string? AvatarUrl, decimal Paid, decimal Owed, decimal IncomeHeld, decimal IncomeShare,
        decimal SettledOut, decimal SettledIn, decimal Net, bool IsMember);
    public record Transfer(int FromUserId, string FromName, int ToUserId, string ToName, decimal Amount);

    /// <summary>Sổ tiền của nhóm trong một khoảng: ai đã bỏ tiền ra (Paid, gồm cả tiền góp quỹ đã được dùng), ai phải chịu (Owed).</summary>
    /// <param name="FundUsed">Phần tiền góp quỹ của từng người đã được dùng để trả đơn (đã cộng sẵn trong Paid).</param>
    /// <param name="IncomeHeld">Tiền thu từng người đang giữ; <param name="IncomeShare">phần tiền thu từng người được chia.</param></param>
    public record Ledger(Dictionary<int, decimal> Paid, Dictionary<int, decimal> Owed, Dictionary<int, decimal> FundUsed,
        Dictionary<int, decimal> IncomeHeld, Dictionary<int, decimal> IncomeShare)
    {
        /// <summary>Chênh lệch (chưa tính trả nợ): trả hộ − phần chi + phần thu được chia − tiền thu đang giữ.</summary>
        public decimal Net(int id) => Paid.GetValueOrDefault(id) - Owed.GetValueOrDefault(id) + IncomeShare.GetValueOrDefault(id) - IncomeHeld.GetValueOrDefault(id);
    }

    /// <summary>
    /// Tính sổ tiền trong [from, to) (để trống = từ trước đến nay):
    /// - Đơn trả tiền mặt / chuyển khoản: người đặt bỏ tiền ra, chia đều cho người ở trong nhóm lúc đặt.
    /// - Đơn trả bằng quỹ: tiền lấy từ phần góp quỹ của từng người (xem <see cref="FundUsesAsync"/>), chia đều như đơn thường.
    /// - Khoản chi tự ghi: người trả bỏ tiền ra, từng người chịu phần đã chia. Khoản thu: ngược chiều.
    /// </summary>
    public async Task<Ledger> LedgerAsync(int groupId, DateTime? from = null, DateTime? to = null)
    {
        var memberIds = await db.GroupMembers.Where(m => m.GroupId == groupId).Select(m => m.UserId).ToListAsync();
        var periods = await PeriodsAsync(groupId);
        var f = from ?? DateTime.MinValue; var t = to ?? DateTime.MaxValue;
        var paid = new Dictionary<int, decimal>();
        var owed = new Dictionary<int, decimal>();
        var fundUsed = new Dictionary<int, decimal>();
        var incomeHeld = new Dictionary<int, decimal>();
        var incomeShare = new Dictionary<int, decimal>();
        static void Add(Dictionary<int, decimal> d, int id, decimal v) => d[id] = d.GetValueOrDefault(id) + v;

        var orders = await db.Orders.Where(o => o.GroupId == groupId && o.Status != OrderStatus.Cancelled
                                                && o.Status != OrderStatus.Returned && o.PaymentMethod != PaymentMethods.Fund
                                                && o.CreatedAt >= f && o.CreatedAt < t)
            .Select(o => new { o.UserId, o.TotalAmount, o.CreatedAt }).ToListAsync();
        foreach (var o in orders)
        {
            Add(paid, o.UserId, o.TotalAmount);
            foreach (var (id, part) in SplitEqual(o.TotalAmount, MembersAt(periods, o.CreatedAt, memberIds))) Add(owed, id, part);
        }

        foreach (var u in (await FundUsesAsync(groupId)).Where(u => u.At >= f && u.At < t))
        {
            foreach (var (id, part) in u.ByUser) { Add(paid, id, part); Add(fundUsed, id, part); }
            foreach (var (id, part) in SplitEqual(u.Amount, MembersAt(periods, u.At, memberIds))) Add(owed, id, part);
        }

        var expenses = await db.GroupExpenses.Include(e => e.Shares).Where(e => e.GroupId == groupId && e.Date >= f && e.Date < t).ToListAsync();
        foreach (var e in expenses)
        {
            // Khoản thu ngược chiều khoản chi: người giữ tiền nợ lại mọi người phần của họ
            var income = e.Type == ExpenseType.Income;
            Add(income ? incomeHeld : paid, e.PaidById, e.Amount);
            foreach (var s in e.Shares) Add(income ? incomeShare : owed, s.UserId, s.Amount);
        }
        return new Ledger(paid, owed, fundUsed, incomeHeld, incomeShare);
    }

    /// <summary>Một đơn trả bằng quỹ: lấy bao nhiêu tiền góp của từng người.</summary>
    public record FundUse(int OrderId, DateTime At, decimal Amount, Dictionary<int, decimal> ByUser);

    /// <summary>
    /// Quỹ là tiền của người đã nạp. Đi theo thời gian: mỗi lần nạp cộng vào "phần còn trong quỹ" của người đó;
    /// mỗi đơn trả bằng quỹ (còn hiệu lực) lấy tiền từ phần còn lại của mọi người theo tỷ lệ.
    /// VD: Tân nạp 300.000, Lan nạp 100.000, đơn 200.000 → lấy của Tân 150.000, của Lan 50.000.
    /// Đơn bị hủy / trả hàng thì tiền đã quay lại quỹ nên bỏ qua. Phần quỹ chưa dùng vẫn là của người nạp, không tính vào công nợ.
    /// </summary>
    public async Task<List<FundUse>> FundUsesAsync(int groupId) => (await FundLedgerAsync(groupId)).uses;

    /// <summary>
    /// Như <see cref="FundUsesAsync"/>, kèm phần tiền của từng người còn nằm trong quỹ (đã nạp − đã dùng − đã được trả lại).
    /// </summary>
    public async Task<(List<FundUse> uses, Dictionary<int, decimal> left)> FundLedgerAsync(int groupId)
    {
        var txs = await db.GroupFundTransactions.Where(x => x.GroupId == groupId && x.Status == "Completed"
                                                            && (x.Type == FundTxType.TopUp || x.Type == FundTxType.Withdraw))
            .Select(x => new { x.UserId, At = x.CompletedAt ?? x.CreatedAt, x.Type, x.Amount }).ToListAsync();
        var topups = txs.Select(x => new { x.UserId, x.At, Amount = x.Type == FundTxType.Withdraw ? -x.Amount : x.Amount }).ToList();
        var orders = await db.Orders.Where(o => o.GroupId == groupId && o.PaymentMethod == PaymentMethods.Fund
                                                && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned)
            .Select(o => new { o.Id, o.CreatedAt, o.TotalAmount }).ToListAsync();
        // Sự kiện theo thời gian; cùng thời điểm thì tính lần nạp trước
        var events = topups.Select(x => (at: x.At, kind: 0, user: x.UserId, order: 0, amount: x.Amount))
            .Concat(orders.Select(o => (at: o.CreatedAt, kind: 1, user: 0, order: o.Id, amount: o.TotalAmount)))
            .OrderBy(e => e.at).ThenBy(e => e.kind).ToList();
        var left = new Dictionary<int, decimal>();
        var uses = new List<FundUse>();
        foreach (var e in events)
        {
            if (e.kind == 0) { left[e.user] = left.GetValueOrDefault(e.user) + e.amount; continue; }
            var pool = left.Where(x => x.Value > 0).ToList();
            var total = pool.Sum(x => x.Value);
            var use = Math.Min(e.amount, total); // quỹ cũ không rõ ai nạp thì phần đó không tính cho ai
            var by = new Dictionary<int, decimal>();
            if (use > 0)
            {
                foreach (var (id, amt) in pool) by[id] = Math.Floor(use * amt / total);
                var biggest = pool.OrderByDescending(x => x.Value).First().Key;
                by[biggest] += use - by.Values.Sum(); // phần lẻ
                foreach (var (id, part) in by) left[id] -= part;
            }
            uses.Add(new FundUse(e.order, e.at, use, by));
        }
        return (uses, left);
    }

    /// <summary>
    /// Công nợ từ trước đến nay. Net > 0: nhóm nợ người này (được nhận lại); Net &lt; 0: người này còn nợ.
    /// Net = trả hộ (gồm tiền góp quỹ đã dùng) − phần chi phải chịu + phần tiền thu được chia − tiền thu đang giữ + đã trả nợ − đã nhận trả nợ. Xem <see cref="LedgerAsync"/>.
    /// </summary>
    public async Task<(List<Balance> balances, List<Transfer> transfers)> DebtsAsync(int groupId)
    {
        var memberIds = await db.GroupMembers.Where(m => m.GroupId == groupId).Select(m => m.UserId).ToListAsync();
        var ledger = await LedgerAsync(groupId);
        var (paid, owed, _, held, share) = ledger;
        void Add(Dictionary<int, decimal> d, int id, decimal v) => d[id] = d.GetValueOrDefault(id) + v;

        var settled = await db.Settlements.Where(s => s.GroupId == groupId && s.Status == "Confirmed").ToListAsync();
        var outD = new Dictionary<int, decimal>();
        var inD = new Dictionary<int, decimal>();
        foreach (var s in settled) { Add(outD, s.FromUserId, s.Amount); Add(inD, s.ToUserId, s.Amount); }

        // Người đã rời nhóm nhưng còn dính khoản cũ vẫn được tính
        var ids = memberIds.Concat(paid.Keys).Concat(owed.Keys).Concat(held.Keys).Concat(share.Keys).Concat(outD.Keys).Concat(inD.Keys).Distinct().ToList();
        var names = await db.Users.Where(u => ids.Contains(u.Id)).ToDictionaryAsync(u => u.Id, u => new { u.FullName, u.AvatarUrl });
        var balances = ids.Select(id =>
        {
            var so = outD.GetValueOrDefault(id); var si = inD.GetValueOrDefault(id);
            return new Balance(id, names[id].FullName, names[id].AvatarUrl, paid.GetValueOrDefault(id), owed.GetValueOrDefault(id),
                held.GetValueOrDefault(id), share.GetValueOrDefault(id), so, si, ledger.Net(id) + so - si, memberIds.Contains(id));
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

    public record Period(int UserId, DateTime From, DateTime? To);

    /// <summary>Lịch sử vào / rời nhóm của mọi người từng ở trong nhóm.</summary>
    public async Task<List<Period>> PeriodsAsync(int groupId) =>
        (await db.GroupMemberPeriods.Where(p => p.GroupId == groupId).Select(p => new { p.UserId, p.JoinedAt, p.LeftAt }).ToListAsync())
        .Select(p => new Period(p.UserId, p.JoinedAt, p.LeftAt)).ToList();

    /// <summary>
    /// Ai cùng chịu một đơn hàng của nhóm: những người đang ở trong nhóm đúng lúc đặt đơn, theo lịch sử vào / rời.
    /// Người vào sau không chịu đơn cũ; người đã rời (hoặc bị xóa) vẫn giữ phần của các đơn lúc họ còn ở trong nhóm,
    /// vào lại thì không bị tính lại từ đầu. Dữ liệu cũ không xác định được thì chia cho thành viên hiện tại.
    /// </summary>
    public static List<int> MembersAt(List<Period> periods, DateTime at, IList<int> currentIds)
    {
        var then = periods.Where(p => p.From <= at && (p.To == null || p.To > at)).Select(p => p.UserId).Distinct().ToList();
        return then.Count > 0 ? then : currentIds.ToList();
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
    /// <param name="at">Ngày của khoản vừa thêm / sửa (ghi lùi về tháng trước thì kiểm tra ngân sách tháng đó). Bỏ trống = hôm nay.</param>
    public async Task CheckBudgetsAsync(int groupId, DateTime? at = null)
    {
        var g = await db.Groups.FindAsync(groupId);
        if (g == null) return;
        var memberIds = await db.GroupMembers.Where(m => m.GroupId == groupId).Select(m => m.UserId).ToListAsync();
        var today = (at ?? DateTime.Today).Date;
        var monthStart = new DateTime(today.Year, today.Month, 1);
        var weekStart = today.AddDays(-(((int)today.DayOfWeek + 6) % 7)); // thứ Hai
        var byCat = await SpendingByCategoryAsync(groupId, monthStart, monthStart.AddMonths(1));
        var monthTotal = byCat.Values.Sum();
        var weekTotal = await TotalSpendingAsync(groupId, weekStart, weekStart.AddDays(7));
        var week = ISOWeek.GetWeekOfYear(today);

        var checks = new List<(string key, string label, decimal spent, decimal limit)>();
        if (g.MonthlyBudget > 0) checks.Add(($"month-{today:yyyy-MM}", $"ngân sách tháng {today:MM/yyyy}", monthTotal, g.MonthlyBudget));
        var thisWeek = weekStart == DateTime.Today.AddDays(-(((int)DateTime.Today.DayOfWeek + 6) % 7));
        if (g.WeeklyBudget > 0) checks.Add(($"week-{today:yyyy}-{week}", thisWeek ? "ngân sách tuần này" : $"ngân sách tuần {weekStart:dd/MM}", weekTotal, g.WeeklyBudget));
        foreach (var cb in await db.GroupCategoryBudgets.Where(c => c.GroupId == groupId && c.MonthlyLimit > 0).ToListAsync())
            checks.Add(($"cat-{cb.Category}-{today:yyyy-MM}", $"ngân sách \"{cb.Category}\" tháng {today:MM/yyyy}", byCat.GetValueOrDefault(cb.Category), cb.MonthlyLimit));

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
    /// Đơn trả bằng quỹ cũng tính phần mình chịu (tiền nạp quỹ chưa dùng thì chưa phải là chi tiêu).
    /// </summary>
    public async Task<PersonalSpending> PersonalSpendingAsync(int uid, DateTime from, DateTime to)
    {
        var personal = await db.Orders.Where(o => o.UserId == uid && o.GroupId == null && o.FormerGroupName == null && o.Status != OrderStatus.Cancelled
                                                  && o.Status != OrderStatus.Returned && o.CreatedAt >= from && o.CreatedAt < to)
            .SumAsync(o => (decimal?)o.TotalAmount) ?? 0;
        var groups = await db.GroupMemberPeriods.Where(p => p.UserId == uid).Select(p => new { p.GroupId, p.Group!.Name }).Distinct().ToListAsync();
        var byGroup = new List<(int, string, decimal)>();
        foreach (var g in groups)
        {
            var periods = await PeriodsAsync(g.GroupId);
            var current = await db.GroupMembers.Where(m => m.GroupId == g.GroupId).Select(m => m.UserId).ToListAsync();
            var orders = await db.Orders.Where(o => o.GroupId == g.GroupId && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned
                                                    && o.CreatedAt >= from && o.CreatedAt < to)
                .Select(o => new { o.TotalAmount, o.CreatedAt }).ToListAsync();
            decimal mine = 0;
            foreach (var o in orders)
                mine += SplitEqual(o.TotalAmount, MembersAt(periods, o.CreatedAt, current)).Where(x => x.id == uid).Sum(x => x.part);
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
        // Tiền nạp quỹ tính là thu; tiền quỹ trả lại cho thành viên thì trừ đi
        var topups = await db.GroupFundTransactions.Where(t => t.GroupId == groupId && (t.Type == FundTxType.TopUp || t.Type == FundTxType.Withdraw) && t.Status == "Completed"
                                                               && t.CompletedAt >= from && t.CompletedAt < to)
            .Select(t => new { at = t.CompletedAt!.Value, amount = t.Type == FundTxType.Withdraw ? -t.Amount : t.Amount }).ToListAsync();
        return buckets.Select(b => new StatPoint(b.label, b.from,
            exp.Where(e => e.income && e.at >= b.from && e.at < b.to).Sum(e => e.amount) + topups.Where(t => t.at >= b.from && t.at < b.to).Sum(t => t.amount),
            orders.Where(o => o.at >= b.from && o.at < b.to).Sum(o => o.amount) + exp.Where(e => !e.income && e.at >= b.from && e.at < b.to).Sum(e => e.amount)))
            .ToList();
    }
}
