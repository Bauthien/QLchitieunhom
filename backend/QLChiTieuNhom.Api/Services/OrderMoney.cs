using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Services;

/// <summary>Tiền của đơn hàng khi trả bằng quỹ nhóm và khi hoàn tiền.</summary>
public static class OrderMoney
{
    /// <summary>
    /// Đơn đã thanh toán bị hủy / trả hàng thì hoàn tiền:
    ///  - Trả bằng quỹ nhóm: cộng lại vào quỹ ngay (RefundStatus = Refunded).
    ///  - Trả bằng VietQR / VNPay / COD đã thu: chờ admin chuyển trả rồi bấm xác nhận (RefundStatus = Pending).
    /// Gọi trong transaction, trước SaveChanges.
    /// </summary>
    public static async Task RefundIfPaidAsync(AppDbContext db, Order o)
    {
        if (!o.IsPaid || o.RefundStatus != null) return;
        o.RefundAmount = o.TotalAmount;
        if (o.PaymentMethod == PaymentMethods.Fund && o.GroupId.HasValue)
        {
            var amount = o.TotalAmount;
            await db.Groups.Where(g => g.Id == o.GroupId)
                .ExecuteUpdateAsync(s => s.SetProperty(g => g.FundBalance, g => g.FundBalance + amount));
            db.GroupFundTransactions.Add(new GroupFundTransaction
            {
                Code = await NewFundCodeAsync(db, "HT"),
                GroupId = o.GroupId.Value, UserId = o.UserId, Type = FundTxType.Refund, Amount = amount,
                Status = "Completed", OrderId = o.Id, Note = $"Hoàn tiền đơn {o.Code}", CompletedAt = DateTime.Now,
            });
            o.RefundStatus = RefundStatus.Refunded;
            o.RefundedAt = DateTime.Now;
        }
        else
        {
            o.RefundStatus = RefundStatus.Pending;
        }
    }

    private static readonly System.Globalization.CultureInfo Vi = new("vi-VN");
    /// <summary>185000 -> "185.000 ₫" (cho thông báo lỗi).</summary>
    public static string Money(decimal v) => v.ToString("N0", Vi) + " ₫";

    /// <summary>Mã giao dịch quỹ: NQ (nạp quỹ), TT (trả đơn), HT (hoàn tiền) + ngày + 4 số.</summary>
    public static async Task<string> NewFundCodeAsync(AppDbContext db, string prefix)
    {
        while (true)
        {
            var code = $"{prefix}{DateTime.Now:yyMMdd}{Random.Shared.Next(1000, 9999)}";
            if (!await db.GroupFundTransactions.AnyAsync(t => t.Code == code)
                && !db.GroupFundTransactions.Local.Any(t => t.Code == code)) return code;
        }
    }
}
