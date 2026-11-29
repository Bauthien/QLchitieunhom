using System.Net;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Models;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>
/// [MEMBER] Xuất báo cáo chi tiêu nhóm theo tháng:
///  - Excel: tệp .csv (UTF-8, Excel mở được tiếng Việt)
///  - PDF: trang báo cáo tự mở hộp thoại In, chọn "Lưu thành PDF"
/// App xin một đường dẫn tạm (hết hạn sau 5 phút) rồi mở trong tab mới, nên không cần gửi token đăng nhập qua địa chỉ.
/// </summary>
[ApiController]
public class GroupReportController(AppDbContext db, IMemoryCache cache, GroupMoney money) : ControllerBase
{
    private record Ticket(int GroupId, int Month, int Year);

    [Authorize]
    [HttpPost("api/groups/{groupId:int}/report-link")]
    public async Task<IActionResult> CreateLink(int groupId, int? month, int? year)
    {
        var uid = User.GetUserId();
        if (!await db.GroupMembers.AnyAsync(m => m.GroupId == groupId && m.UserId == uid))
            return StatusCode(403, new { message = "Bạn không ở trong nhóm này" });
        var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(16));
        cache.Set($"report:{token}", new Ticket(groupId, month ?? DateTime.Today.Month, year ?? DateTime.Today.Year), TimeSpan.FromMinutes(5));
        return Ok(new { csvUrl = $"/api/reports/{token}/excel", pdfUrl = $"/api/reports/{token}/pdf" });
    }

    [HttpGet("api/reports/{token}/excel")]
    public async Task<IActionResult> Excel(string token)
    {
        if (!cache.TryGetValue($"report:{token}", out Ticket? t) || t == null) return NotFound("Đường dẫn đã hết hạn, hãy bấm xuất lại trong app");
        var r = await Build(t);
        var sb = new StringBuilder();
        string C(object? v) => "\"" + (v?.ToString() ?? "").Replace("\"", "\"\"") + "\"";
        void Row(params object?[] cells) => sb.AppendLine(string.Join(",", cells.Select(C)));
        Row($"Báo cáo chi tiêu nhóm {r.GroupName} - tháng {t.Month}/{t.Year}");
        Row("Tổng chi", r.Total); Row("Tổng thu", r.Income); Row("Ngân sách tháng", r.Budget);
        Row();
        Row("Ngày", "Loại", "Nội dung", "Danh mục", "Người trả / giữ tiền", "Số tiền", "Ghi chú");
        foreach (var x in r.Lines) Row(x.Date.ToString("dd/MM/yyyy"), x.Kind, x.Title, x.Category, x.Person, x.Amount, x.Note);
        Row();
        Row("Thành viên", "Đã trả hộ trong tháng", "Phải chịu trong tháng", "Chênh lệch");
        foreach (var m in r.Members) Row(m.Name, m.Paid, m.Owed, m.Paid - m.Owed);
        Row();
        Row("Gợi ý trả nợ (tính đến nay)");
        foreach (var x in r.Transfers) Row($"{x.FromName} trả {x.ToName}", x.Amount);
        // BOM để Excel nhận đúng UTF-8 tiếng Việt
        var bytes = Encoding.UTF8.GetPreamble().Concat(Encoding.UTF8.GetBytes(sb.ToString())).ToArray();
        return File(bytes, "text/csv; charset=utf-8", $"chi-tieu-{Slug(r.GroupName)}-{t.Month:00}-{t.Year}.csv");
    }

    [HttpGet("api/reports/{token}/pdf")]
    public async Task<IActionResult> Pdf(string token)
    {
        if (!cache.TryGetValue($"report:{token}", out Ticket? t) || t == null)
            return Content("<p style='font-family:sans-serif'>Đường dẫn đã hết hạn, hãy bấm xuất lại trong app.</p>", "text/html; charset=utf-8");
        var r = await Build(t);
        string E(object? v) => WebUtility.HtmlEncode(v?.ToString() ?? "");
        string M(decimal v) => OrderMoney.Money(v);
        var lines = string.Concat(r.Lines.Select(x =>
            $"<tr><td>{x.Date:dd/MM}</td><td>{E(x.Kind)}</td><td>{E(x.Title)}</td><td>{E(x.Category)}</td><td>{E(x.Person)}</td><td class=n>{M(x.Amount)}</td></tr>"));
        var members = string.Concat(r.Members.Select(m =>
            $"<tr><td>{E(m.Name)}</td><td class=n>{M(m.Paid)}</td><td class=n>{M(m.Owed)}</td><td class=n>{M(m.Paid - m.Owed)}</td></tr>"));
        var transfers = r.Transfers.Count == 0 ? "<p>Không ai nợ ai.</p>"
            : "<ul>" + string.Concat(r.Transfers.Select(x => $"<li>{E(x.FromName)} trả {E(x.ToName)}: <b>{M(x.Amount)}</b></li>")) + "</ul>";
        var budget = r.Budget > 0 ? M(r.Budget) : "Không đặt";
        var html = $$"""
            <!doctype html><html lang="vi"><head><meta charset="utf-8"><title>Báo cáo {{E(r.GroupName)}} {{t.Month}}/{{t.Year}}</title>
            <style>{{Css}}</style></head><body>
            <button onclick="window.print()" style="float:right;padding:8px 16px">In / Lưu PDF</button>
            <h1>Báo cáo chi tiêu nhóm {{E(r.GroupName)}}</h1>
            <div class="sub">Tháng {{t.Month}}/{{t.Year}} · xuất lúc {{DateTime.Now:HH:mm dd/MM/yyyy}}</div>
            <div class="cards"><div class="card">Tổng chi<b>{{M(r.Total)}}</b></div><div class="card">Tổng thu<b>{{M(r.Income)}}</b></div>
            <div class="card">Ngân sách tháng<b>{{budget}}</b></div></div>
            <h2>Các khoản trong tháng</h2>
            <table><tr><th>Ngày</th><th>Loại</th><th>Nội dung</th><th>Danh mục</th><th>Người trả</th><th class=n>Số tiền</th></tr>{{lines}}</table>
            <h2>Theo thành viên</h2>
            <table><tr><th>Thành viên</th><th class=n>Đã trả hộ</th><th class=n>Phải chịu</th><th class=n>Chênh lệch</th></tr>{{members}}</table>
            <h2>Gợi ý trả nợ (tính đến nay)</h2>{{transfers}}
            <script>setTimeout(function(){window.print()},400)</script>
            </body></html>
            """;
        return Content(html, "text/html; charset=utf-8");
    }

    private const string Css = """
              body{font-family:Arial,Helvetica,sans-serif;color:#0f172a;margin:32px} h1{color:#0c4a6e;margin:0}
              .sub{color:#64748b;margin:4px 0 20px} .cards{display:flex;gap:12px;margin-bottom:20px}
              .card{border:1px solid #e2e8f0;border-radius:10px;padding:10px 16px} .card b{display:block;font-size:20px;color:#0c4a6e}
              table{width:100%;border-collapse:collapse;margin:8px 0 20px;font-size:13px}
              th,td{border-bottom:1px solid #e2e8f0;padding:6px 8px;text-align:left} th{background:#f1f5f9} .n{text-align:right;white-space:nowrap}
              h2{font-size:16px;color:#0c4a6e;margin-top:24px} @media print{button{display:none}}
        """;

    private record Line(DateTime Date, string Kind, string Title, string Category, string Person, decimal Amount, string? Note);
    private record MemberRow(string Name, decimal Paid, decimal Owed);
    private record Report(string GroupName, decimal Total, decimal Income, decimal Budget, List<Line> Lines, List<MemberRow> Members, List<GroupMoney.Transfer> Transfers);

    private async Task<Report> Build(Ticket t)
    {
        var start = new DateTime(t.Year, t.Month, 1);
        var end = start.AddMonths(1);
        var g = await db.Groups.Include(x => x.Members).ThenInclude(m => m.User).FirstAsync(x => x.Id == t.GroupId);
        var memberIds = g.Members.Select(m => m.UserId).ToList();
        var orders = await db.Orders.Include(o => o.User).Include(o => o.Items)
            .Where(o => o.GroupId == t.GroupId && o.Status != OrderStatus.Cancelled && o.Status != OrderStatus.Returned && o.CreatedAt >= start && o.CreatedAt < end)
            .AsSplitQuery().ToListAsync();
        var expenses = await db.GroupExpenses.Include(e => e.PaidBy).Include(e => e.Shares)
            .Where(e => e.GroupId == t.GroupId && e.Date >= start && e.Date < end).ToListAsync();

        var lines = orders.Select(o => new Line(o.CreatedAt, "Đơn hàng", $"{o.Code}: {string.Join(", ", o.Items.Select(i => $"{i.ProductName} x{i.Quantity}"))}",
                "Mua trong app", o.PaymentMethod == PaymentMethods.Fund ? "Quỹ nhóm" : o.User!.FullName, o.TotalAmount, null))
            .Concat(expenses.Select(e => new Line(e.Date, e.Type == ExpenseType.Income ? "Khoản thu" : "Khoản chi", e.Title, e.Category,
                e.PaidBy!.FullName, e.Amount, e.Note)))
            .OrderBy(x => x.Date).ToList();

        var paid = new Dictionary<int, decimal>(); var owed = new Dictionary<int, decimal>();
        void Add(Dictionary<int, decimal> d, int k, decimal v) => d[k] = d.GetValueOrDefault(k) + v;
        var joined = g.Members.Select(m => (m.UserId, m.JoinedAt)).ToList();
        foreach (var o in orders.Where(o => o.PaymentMethod != PaymentMethods.Fund))
        {
            Add(paid, o.UserId, o.TotalAmount);
            foreach (var (k, part) in GroupMoney.SplitEqual(o.TotalAmount, GroupMoney.MembersAt(joined, o.CreatedAt))) Add(owed, k, part);
        }
        foreach (var e in expenses)
        {
            var sign = e.Type == ExpenseType.Income ? -1 : 1;
            Add(paid, e.PaidById, sign * e.Amount);
            foreach (var s in e.Shares) Add(owed, s.UserId, sign * s.Amount);
        }
        var members = g.Members.Select(m => new MemberRow(m.User!.FullName, paid.GetValueOrDefault(m.UserId), owed.GetValueOrDefault(m.UserId))).ToList();
        var (_, transfers) = await money.DebtsAsync(t.GroupId);
        return new Report(g.Name, orders.Sum(o => o.TotalAmount) + expenses.Where(e => e.Type == ExpenseType.Expense).Sum(e => e.Amount),
            expenses.Where(e => e.Type == ExpenseType.Income).Sum(e => e.Amount), g.MonthlyBudget, lines, members, transfers);
    }

    private static string Slug(string s)
    {
        var normalized = s.Normalize(NormalizationForm.FormD);
        var chars = normalized.Where(c => System.Globalization.CharUnicodeInfo.GetUnicodeCategory(c) != System.Globalization.UnicodeCategory.NonSpacingMark)
            .Select(c => c == 'đ' || c == 'Đ' ? 'd' : char.IsLetterOrDigit(c) ? char.ToLowerInvariant(c) : '-');
        return string.Join("-", new string(chars.ToArray()).Split('-', StringSplitOptions.RemoveEmptyEntries));
    }
}
