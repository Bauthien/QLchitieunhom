using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Models;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>
/// Đăng nhập bằng Zalo (OAuth v4 + PKCE của Zalo).
/// Luồng: app mở /api/auth/zalo/start -> chuyển sang trang Zalo -> người dùng đồng ý ->
/// Zalo gọi về /api/auth/zalo/callback -> server đổi mã lấy thông tin người dùng, cấp JWT ->
/// quay lại app kèm token ở phần sau dấu # của địa chỉ.
///
/// Cấu hình trong appsettings.Local.json (lấy ở https://developers.zalo.me -> ứng dụng của bạn):
///   "Zalo": { "AppId": "...", "SecretKey": "..." }
/// và khai báo Callback URL trong trang Zalo: {địa chỉ backend}/api/auth/zalo/callback
/// </summary>
[ApiController]
[Route("api/auth/zalo")]
public class ZaloAuthController(AppDbContext db, TokenService tokens, IConfiguration config, IMemoryCache cache,
    IHttpClientFactory httpFactory, ILogger<ZaloAuthController> log) : ControllerBase
{
    private string AppId => config["Zalo:AppId"] ?? "";
    private string SecretKey => config["Zalo:SecretKey"] ?? "";
    private bool Enabled => AppId.Length > 0 && SecretKey.Length > 0;

    /// <summary>App hỏi xem server đã cấu hình Zalo chưa (chưa thì hiện hướng dẫn thay vì mở Zalo).</summary>
    [HttpGet("config")]
    public IActionResult Config() => Ok(new { enabled = Enabled, callbackUrl = CallbackUrl() });

    [HttpGet("start")]
    public IActionResult Start(string? returnUrl)
    {
        if (!Enabled) return BadRequest(new { message = "Máy chủ chưa cấu hình đăng nhập Zalo (Zalo:AppId, Zalo:SecretKey)" });
        var back = SafeReturnUrl(returnUrl);
        if (back == null) return BadRequest(new { message = "Địa chỉ quay lại không hợp lệ" });

        var verifier = Base64Url(RandomNumberGenerator.GetBytes(32));
        var challenge = Base64Url(SHA256.HashData(Encoding.ASCII.GetBytes(verifier)));
        var state = Base64Url(RandomNumberGenerator.GetBytes(16));
        cache.Set($"zalo:{state}", (verifier, back), TimeSpan.FromMinutes(10));

        var url = "https://oauth.zaloapp.com/v4/permission" +
                  $"?app_id={Uri.EscapeDataString(AppId)}&redirect_uri={Uri.EscapeDataString(CallbackUrl())}" +
                  $"&code_challenge={challenge}&state={state}";
        return Redirect(url);
    }

    [HttpGet("callback")]
    public async Task<IActionResult> Callback(string? code, string? state)
    {
        if (state == null || !cache.TryGetValue($"zalo:{state}", out (string verifier, string back) saved))
            return BadRequest(new { message = "Phiên đăng nhập Zalo đã hết hạn, vui lòng thử lại" });
        cache.Remove($"zalo:{state}");
        if (string.IsNullOrEmpty(code)) return Back(saved.back, error: "Bạn đã hủy đăng nhập Zalo");

        try
        {
            var http = httpFactory.CreateClient();
            // 1) Đổi mã (code) lấy access token
            using var tokenReq = new HttpRequestMessage(HttpMethod.Post, "https://oauth.zaloapp.com/v4/access_token")
            {
                Content = new FormUrlEncodedContent(new Dictionary<string, string>
                {
                    ["app_id"] = AppId, ["code"] = code, ["code_verifier"] = saved.verifier, ["grant_type"] = "authorization_code",
                }),
            };
            tokenReq.Headers.Add("secret_key", SecretKey);
            using var tokenRes = await http.SendAsync(tokenReq);
            using var tokenJson = JsonDocument.Parse(await tokenRes.Content.ReadAsStringAsync());
            if (!tokenJson.RootElement.TryGetProperty("access_token", out var at))
            {
                log.LogWarning("Zalo access_token lỗi: {Body}", tokenJson.RootElement.ToString());
                return Back(saved.back, error: "Zalo từ chối đăng nhập, vui lòng thử lại");
            }

            // 2) Lấy thông tin người dùng
            using var meReq = new HttpRequestMessage(HttpMethod.Get, "https://graph.zalo.me/v2.0/me?fields=id,name,picture");
            meReq.Headers.Add("access_token", at.GetString());
            using var meRes = await http.SendAsync(meReq);
            using var me = JsonDocument.Parse(await meRes.Content.ReadAsStringAsync());
            var root = me.RootElement;
            if (!root.TryGetProperty("id", out var idEl)) return Back(saved.back, error: "Không lấy được thông tin tài khoản Zalo");
            var zaloId = idEl.GetString()!;
            var name = root.TryGetProperty("name", out var n) ? n.GetString() ?? "Người dùng Zalo" : "Người dùng Zalo";
            string? picture = null;
            if (root.TryGetProperty("picture", out var p) && p.TryGetProperty("data", out var d) && d.TryGetProperty("url", out var u))
                picture = u.GetString();

            // 3) Tìm / tạo tài khoản. Zalo không trả email nên dùng email nội bộ theo id Zalo.
            var mail = $"zalo_{zaloId}@zalo.local";
            var user = await db.Users.FirstOrDefaultAsync(x => x.Email == mail);
            if (user == null)
            {
                user = new User { Email = mail, FullName = name, AvatarUrl = picture, Provider = "zalo", Role = Roles.Member, IsEmailVerified = true };
                db.Users.Add(user);
            }
            if (user.IsLocked) return Back(saved.back, error: "Tài khoản đã bị khóa");
            user.AvatarUrl ??= picture;
            await db.SaveChangesAsync();
            return Back(saved.back, token: tokens.CreateToken(user));
        }
        catch (Exception ex)
        {
            log.LogWarning(ex, "Đăng nhập Zalo lỗi");
            return Back(saved.back, error: "Không kết nối được Zalo, vui lòng thử lại");
        }
    }

    /// <summary>Quay lại app: token / lỗi đặt sau dấu # (trình duyệt không gửi phần này lên server, không lưu vào log).</summary>
    private RedirectResult Back(string back, string? token = null, string? error = null) =>
        Redirect(token != null ? $"{back}#zalo_token={token}" : $"{back}#zalo_error={Uri.EscapeDataString(error ?? "")}");

    /// <summary>Chỉ cho quay về chính máy chủ này hoặc localhost (chống chuyển hướng sang trang lạ).</summary>
    private string? SafeReturnUrl(string? returnUrl)
    {
        var self = $"{Scheme()}://{Request.Host}/";
        if (string.IsNullOrWhiteSpace(returnUrl)) return self;
        if (!Uri.TryCreate(returnUrl, UriKind.Absolute, out var uri) || (uri.Scheme != "http" && uri.Scheme != "https")) return null;
        var ok = uri.Host == Request.Host.Host || uri.Host == "localhost" || uri.Host == "127.0.0.1";
        return ok ? uri.GetLeftPart(UriPartial.Path) : null;
    }

    private string CallbackUrl() => config["Zalo:CallbackUrl"] is { Length: > 0 } fixedUrl
        ? fixedUrl
        : $"{Scheme()}://{Request.Host}/api/auth/zalo/callback";

    // Chạy sau ngrok: ngrok gọi vào bằng http nhưng người dùng mở https
    private string Scheme() => Request.Headers["X-Forwarded-Proto"].FirstOrDefault() ?? Request.Scheme;

    private static string Base64Url(byte[] bytes) => Convert.ToBase64String(bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_');
}
