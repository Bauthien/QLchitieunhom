using System.Text;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Services;

/// <summary>
/// Tự tạo nội dung mã QR thanh toán (không gọi dịch vụ bên ngoài).
/// - VietQR: chuỗi chuẩn EMVCo/NAPAS (ứng dụng ngân hàng quét được), cấu hình STK ở mục "Payment".
/// - VNPay: đường dẫn thanh toán dạng sandbox (giả lập).
/// App có nút "Giả lập thanh toán thành công" để hoàn tất đơn khi demo.
/// </summary>
public class PaymentQrService(IConfiguration config)
{
    public object BuildPaymentInfo(Order order)
    {
        var amount = (long)order.TotalAmount;
        var content = $"TT {order.Code}";
        if (order.PaymentMethod == PaymentMethods.VnPay)
        {
            var url = "https://sandbox.vnpayment.vn/paymentv2/vpcpay.html" +
                      $"?vnp_Amount={amount * 100}&vnp_TxnRef={order.Code}&vnp_OrderInfo={Uri.EscapeDataString(content)}" +
                      $"&vnp_TmnCode={config["Payment:VnPayTmnCode"] ?? "DEMO0001"}&vnp_CreateDate={DateTime.Now:yyyyMMddHHmmss}";
            return new { method = order.PaymentMethod, qrData = url, amount, content, provider = "VNPay Sandbox (giả lập)" };
        }

        return BuildTransfer(amount, content, order.PaymentMethod);
    }

    /// <summary>Thông tin chuyển khoản VietQR (dùng cho thanh toán đơn và nạp quỹ nhóm).</summary>
    public object BuildTransfer(long amount, string content, string method = PaymentMethods.VietQr)
    {
        var bin = config["Payment:BankBin"] ?? "970436";
        var acc = config["Payment:AccountNo"] ?? "1234567890";
        return new
        {
            method,
            qrData = BuildVietQr(bin, acc, amount, content),
            amount,
            content,
            provider = "VietQR",
            bankName = config["Payment:BankName"] ?? "Vietcombank",
            accountNo = acc,
            accountName = config["Payment:AccountName"] ?? "QL CHI TIEU NHOM",
        };
    }

    // ===== Chuẩn EMVCo cho VietQR =====
    private static string Tlv(string id, string value) => $"{id}{value.Length:D2}{value}";

    public static string BuildVietQr(string bankBin, string accountNo, long amount, string content)
    {
        var beneficiary = Tlv("00", bankBin) + Tlv("01", accountNo);
        var merchant = Tlv("00", "A000000727") + Tlv("01", beneficiary) + Tlv("02", "QRIBFTTA");
        var sb = new StringBuilder()
            .Append(Tlv("00", "01"))
            .Append(Tlv("01", "12"))           // QR động (có số tiền)
            .Append(Tlv("38", merchant))
            .Append(Tlv("53", "704"))          // VND
            .Append(Tlv("54", amount.ToString()))
            .Append(Tlv("58", "VN"))
            .Append(Tlv("62", Tlv("08", content)))
            .Append("6304");
        return sb + Crc16(sb.ToString()).ToString("X4");
    }

    private static ushort Crc16(string data)
    {
        ushort crc = 0xFFFF;
        foreach (var b in Encoding.UTF8.GetBytes(data))
        {
            crc ^= (ushort)(b << 8);
            for (var i = 0; i < 8; i++)
                crc = (crc & 0x8000) != 0 ? (ushort)((crc << 1) ^ 0x1021) : (ushort)(crc << 1);
        }
        return crc;
    }
}
