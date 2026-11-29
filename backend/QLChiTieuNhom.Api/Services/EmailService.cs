using System.Net;
using System.Net.Mail;

namespace QLChiTieuNhom.Api.Services;

/// <summary>
/// Gửi email qua SMTP. Điền tài khoản trong appsettings.Local.json (xem appsettings.Local.example.json).
/// Nếu chưa cấu hình SMTP thì chạy ở CHẾ ĐỘ DEMO: mã OTP được in ra console
/// và trả về cho app để vẫn demo được chức năng xác thực email / quên mật khẩu.
/// </summary>
public class EmailService(IConfiguration config, ILogger<EmailService> logger)
{
    public bool IsConfigured => !string.IsNullOrWhiteSpace(config["Smtp:User"]) && !string.IsNullOrWhiteSpace(config["Smtp:Password"]);

    public async Task SendOtpAsync(string toEmail, string otp, string purpose)
    {
        var title = purpose switch { "reset" => "Đặt lại mật khẩu", "email" => "Xác nhận email mới", _ => "Xác thực tài khoản" };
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
        var host = string.IsNullOrWhiteSpace(config["Smtp:Host"]) ? "smtp.gmail.com" : config["Smtp:Host"]!;
        var port = int.TryParse(config["Smtp:Port"], out var p) ? p : 587;
        var user = config["Smtp:User"]!.Trim();
        // Mật khẩu ứng dụng Gmail hiển thị có dấu cách (abcd efgh ...), bỏ đi cho chắc
        var password = config["Smtp:Password"]!.Replace(" ", "");
        var from = string.IsNullOrWhiteSpace(config["Smtp:From"]) ? user : config["Smtp:From"]!.Trim();

        using var client = new SmtpClient(host, port)
        {
            EnableSsl = true,
            Timeout = 20000,
            Credentials = new NetworkCredential(user, password),
        };
        using var msg = new MailMessage(new MailAddress(from, "QL Chi Tiêu Nhóm"), new MailAddress(toEmail))
        {
            Subject = $"[QL Chi Tiêu Nhóm] {title}",
            Body = body,
            IsBodyHtml = true,
        };
        try
        {
            await client.SendMailAsync(msg);
        }
        catch (Exception ex) when (ex is SmtpException or InvalidOperationException or FormatException)
        {
            logger.LogError(ex, "Gửi email tới {Email} thất bại", toEmail);
            // InvalidOperationException -> middleware trả 400 kèm câu báo lỗi này cho app
            throw new InvalidOperationException(
                "Không gửi được email OTP. Kiểm tra lại tài khoản Gmail và mật khẩu ứng dụng trong appsettings.Local.json.");
        }
    }
}
