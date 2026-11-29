using System.Security.Cryptography;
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
/// [DÙNG CHUNG] Xác thực: đăng ký, đăng nhập, Google, Facebook, xác thực email,
/// quên mật khẩu, đổi mật khẩu, hồ sơ cá nhân.
/// </summary>
[ApiController]
[Route("api/auth")]
public class AuthController(AppDbContext db, TokenService tokens, EmailService email, FirebaseTokenValidator firebase, FileStorageService files) : ControllerBase
{
    private const string PurposeVerify = "verify";
    private const string PurposeReset = "reset";

    [HttpPost("register")]
    public async Task<IActionResult> Register(RegisterRequest req)
    {
        var mail = req.Email.Trim().ToLower();
        var existing = await db.Users.FirstOrDefaultAsync(u => u.Email == mail);
        if (existing is { IsEmailVerified: true })
            return Conflict(new { message = "Email này đã được đăng ký" });

        var user = existing ?? new User { Email = mail };
        user.FullName = req.FullName.Trim();
        user.Phone = req.Phone;
        user.PasswordHash = BCrypt.Net.BCrypt.HashPassword(req.Password);
        user.Role = Roles.Member;
        if (existing == null) db.Users.Add(user);

        var otp = await IssueOtpAsync(user, PurposeVerify);
        return Ok(new { message = "Đăng ký thành công. Vui lòng nhập mã OTP đã gửi tới email.", email = mail, devOtp = otp });
    }

    [HttpPost("verify-email")]
    public async Task<IActionResult> VerifyEmail(VerifyEmailRequest req)
    {
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == req.Email.Trim().ToLower());
        if (user == null) return NotFound(new { message = "Không tìm thấy tài khoản" });
        if (!CheckOtp(user, req.Otp, PurposeVerify)) return BadRequest(new { message = "Mã OTP không đúng hoặc đã hết hạn" });

        user.IsEmailVerified = true;
        ClearOtp(user);
        await db.SaveChangesAsync();
        return Ok(new AuthResponse(tokens.CreateToken(user), UserDto.From(user)));
    }

    [HttpPost("resend-otp")]
    public async Task<IActionResult> ResendOtp(ResendOtpRequest req)
    {
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == req.Email.Trim().ToLower());
        if (user == null) return NotFound(new { message = "Không tìm thấy tài khoản" });
        var purpose = req.Purpose == PurposeReset ? PurposeReset : PurposeVerify;
        var otp = await IssueOtpAsync(user, purpose);
        return Ok(new { message = "Đã gửi lại mã OTP", devOtp = otp });
    }

    [HttpPost("login")]
    public async Task<IActionResult> Login(LoginRequest req)
    {
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == req.Email.Trim().ToLower());
        if (user?.PasswordHash == null || !BCrypt.Net.BCrypt.Verify(req.Password, user.PasswordHash))
            return Unauthorized(new { message = "Sai email hoặc mật khẩu" });
        if (user.IsLocked) return StatusCode(403, new { message = "Tài khoản đã bị khóa, vui lòng liên hệ quản trị viên" });
        if (!user.IsEmailVerified)
        {
            var otp = await IssueOtpAsync(user, PurposeVerify);
            return StatusCode(403, new { code = "EMAIL_NOT_VERIFIED", message = "Email chưa được xác thực. Mã OTP mới đã được gửi.", email = user.Email, devOtp = otp });
        }
        return Ok(new AuthResponse(tokens.CreateToken(user), UserDto.From(user)));
    }

    /// <summary>Đăng nhập Google: app gửi Firebase ID token, server xác minh rồi cấp JWT riêng.</summary>
    [HttpPost("google")]
    public Task<IActionResult> GoogleLogin(SocialLoginRequest req) => SocialLoginAsync(req.IdToken, "google.com", "google", "Google");

    /// <summary>Đăng nhập Facebook: tương tự Google, Firebase Auth cấp ID token sau khi đăng nhập Facebook.</summary>
    [HttpPost("facebook")]
    public Task<IActionResult> FacebookLogin(SocialLoginRequest req) => SocialLoginAsync(req.IdToken, "facebook.com", "facebook", "Facebook");

    /// <summary>
    /// Dùng chung cho Google / Facebook: xác minh token, tìm user theo email (chưa có thì tạo mới role Member), cấp JWT.
    /// </summary>
    private async Task<IActionResult> SocialLoginAsync(string idToken, string firebaseProvider, string provider, string label)
    {
        FirebaseUserInfo info;
        try { info = await firebase.ValidateAsync(idToken); }
        catch (Exception) { return Unauthorized(new { message = $"Token {label} không hợp lệ" }); }
        if (info.Provider != firebaseProvider)
            return Unauthorized(new { message = $"Token không phải của {label}" });

        // Tài khoản Facebook đăng ký bằng số điện thoại có thể không có email -> tạo email nội bộ theo uid.
        var mail = (info.Email ?? $"{provider}_{info.Uid}@{provider}.local").ToLower();
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == mail);
        if (user == null)
        {
            user = new User { Email = mail, FullName = info.Name, AvatarUrl = info.Picture, Provider = provider, Role = Roles.Member };
            db.Users.Add(user);
        }
        if (user.IsLocked) return StatusCode(403, new { message = "Tài khoản đã bị khóa" });
        user.IsEmailVerified = true;
        user.AvatarUrl ??= info.Picture;
        await db.SaveChangesAsync();
        return Ok(new AuthResponse(tokens.CreateToken(user), UserDto.From(user)));
    }

    [HttpPost("forgot-password")]
    public async Task<IActionResult> ForgotPassword(ForgotPasswordRequest req)
    {
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == req.Email.Trim().ToLower());
        if (user == null) return NotFound(new { message = "Email chưa được đăng ký" });
        var otp = await IssueOtpAsync(user, PurposeReset);
        return Ok(new { message = "Mã OTP đặt lại mật khẩu đã được gửi tới email", devOtp = otp });
    }

    [HttpPost("reset-password")]
    public async Task<IActionResult> ResetPassword(ResetPasswordRequest req)
    {
        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == req.Email.Trim().ToLower());
        if (user == null || !CheckOtp(user, req.Otp, PurposeReset))
            return BadRequest(new { message = "Mã OTP không đúng hoặc đã hết hạn" });
        user.PasswordHash = BCrypt.Net.BCrypt.HashPassword(req.NewPassword);
        user.IsEmailVerified = true; // nhận được OTP qua email nghĩa là email hợp lệ
        ClearOtp(user);
        await db.SaveChangesAsync();
        return Ok(new { message = "Đặt lại mật khẩu thành công, vui lòng đăng nhập" });
    }

    [Authorize]
    [HttpPost("change-password")]
    public async Task<IActionResult> ChangePassword(ChangePasswordRequest req)
    {
        var user = await db.Users.FindAsync(User.GetUserId());
        if (user == null) return Unauthorized();
        // Tài khoản Google chưa có mật khẩu thì được đặt mật khẩu mới luôn
        if (user.PasswordHash != null &&
            (req.CurrentPassword == null || !BCrypt.Net.BCrypt.Verify(req.CurrentPassword, user.PasswordHash)))
            return BadRequest(new { message = "Mật khẩu hiện tại không đúng" });
        user.PasswordHash = BCrypt.Net.BCrypt.HashPassword(req.NewPassword);
        await db.SaveChangesAsync();
        return Ok(new { message = "Đổi mật khẩu thành công" });
    }

    [Authorize]
    [HttpGet("me")]
    public async Task<IActionResult> Me()
    {
        var user = await db.Users.FindAsync(User.GetUserId());
        return user == null ? Unauthorized() : Ok(UserDto.From(user));
    }

    [Authorize]
    [HttpPut("me")]
    public async Task<IActionResult> UpdateProfile(UpdateProfileRequest req)
    {
        var user = await db.Users.FindAsync(User.GetUserId());
        if (user == null) return Unauthorized();
        user.FullName = req.FullName.Trim();
        user.Phone = req.Phone;
        user.Address = req.Address;
        await db.SaveChangesAsync();
        return Ok(UserDto.From(user));
    }

    /// <summary>Đổi ảnh đại diện: lưu ảnh mới vào wwwroot/uploads/avatars rồi xóa ảnh cũ (nếu là ảnh đã upload).</summary>
    [Authorize]
    [HttpPost("me/avatar")]
    public async Task<IActionResult> UpdateAvatar(IFormFile? image)
    {
        if (image == null) return BadRequest(new { message = "Vui lòng chọn ảnh" });
        var user = await db.Users.FindAsync(User.GetUserId());
        if (user == null) return Unauthorized();
        var url = await files.SaveImageAsync(image, "avatars");
        files.Delete(user.AvatarUrl);   // ảnh Google (https://...) không bị xóa vì không nằm trong /uploads/
        user.AvatarUrl = url;
        await db.SaveChangesAsync();
        return Ok(UserDto.From(user));
    }

    // ===== OTP helpers =====
    /// <summary>Tạo OTP 6 số, lưu DB, gửi email. Trả về OTP nếu đang ở chế độ demo (chưa cấu hình SMTP).</summary>
    private async Task<string?> IssueOtpAsync(User user, string purpose)
    {
        var otp = RandomNumberGenerator.GetInt32(0, 1_000_000).ToString("D6");
        user.OtpCode = otp;
        user.OtpPurpose = purpose;
        user.OtpExpiresAt = DateTime.Now.AddMinutes(10);
        await db.SaveChangesAsync();
        await email.SendOtpAsync(user.Email, otp, purpose);
        return email.IsConfigured ? null : otp;
    }

    private static bool CheckOtp(User u, string otp, string purpose) =>
        u.OtpCode == otp.Trim() && u.OtpPurpose == purpose && u.OtpExpiresAt > DateTime.Now;

    private static void ClearOtp(User u)
    {
        u.OtpCode = null;
        u.OtpPurpose = null;
        u.OtpExpiresAt = null;
    }
}
