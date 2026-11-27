using System.Net;
using System.Net.Mail;

namespace QLChiTieuNhom.Api.Services;

/// <summary>
/// Gửi email qua SMTP (cấu hình mục "Smtp" trong appsettings.json).
/// Nếu chưa cấu hình SMTP thì chạy ở CHẾ ĐỘ DEMO: mã OTP được in ra console
/// và trả về cho app để vẫn demo được chức năng xác thực email / quên mật khẩu.
/// </summary>
public class EmailService(IConfiguration config, ILogger<EmailService> logger)
{
    public bool IsConfigured => !string.IsNullOrWhiteSpace(config["Smtp:User"]) && !string.IsNullOrWhiteSpace(config["Smtp:Password"]);

    public async Task SendOtpAsync(string toEmail, string otp, string purpose)
    {
        var title = purpose == "reset" ? "Đặt lại mật khẩu" : "Xác thực tài khoản";
        if (!IsConfigured)
        {
            logger.LogWarning("\n========== [DEMO EMAIL] ==========\n Tới: {Email}\n {Title}: mã OTP = {Otp}\n==================================", toEmail, title, otp);
            return;
        }

        var body = $"""
            <div style="font-family:Arial,sans-serif;max-width:480px;margin:auto">
              <h2 style="color:#0284C7">QL Chi Tiêu Nhóm</h2>
              <p>{title} - mã OTP của bạn là:</p>
              <p style="font-size:32px;font-weight:bold;letter-spacing:8px;color:#0C4A6E">{otp}</p>
              <p>Mã có hiệu lực trong 10 phút. Nếu bạn không yêu cầu, hãy bỏ qua email này.</p>
            </div>
            """;
        using var client = new SmtpClient(config["Smtp:Host"] ?? "smtp.gmail.com", int.Parse(config["Smtp:Port"] ?? "587"))
        {
            EnableSsl = true,
            Credentials = new NetworkCredential(config["Smtp:User"], config["Smtp:Password"]),
        };
        var from = config["Smtp:From"] ?? config["Smtp:User"]!;
        using var msg = new MailMessage(from, toEmail, $"[QL Chi Tiêu Nhóm] {title}", body) { IsBodyHtml = true };
        await client.SendMailAsync(msg);
    }
}
