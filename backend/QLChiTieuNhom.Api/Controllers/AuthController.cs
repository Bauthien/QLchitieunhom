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
public class AuthController(AppDbContext db, TokenService tokens, EmailService email, FirebaseTokenValidator firebase, FileStorageService files,
    GroupMoney money) : ControllerBase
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
        if (!await CheckOtpAsync(user, req.Otp, PurposeVerify)) return BadRequest(new { message = OtpError(user) });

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
        if (user == null || !await CheckOtpAsync(user, req.Otp, PurposeReset))
            return BadRequest(new { message = user == null ? "Mã OTP không đúng hoặc đã hết hạn" : OtpError(user) });
        user.PasswordHash = BCrypt.Net.BCrypt.HashPassword(req.NewPassword);
        user.TokenVersion++; // quên mật khẩu: đăng xuất mọi phiên cũ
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
        user.TokenVersion++; // các máy khác đang đăng nhập bị đăng xuất
        await db.SaveChangesAsync();
        // Máy đang dùng nhận token mới để không bị đăng xuất
        return Ok(new { message = "Đổi mật khẩu thành công. Các thiết bị khác đã được đăng xuất", token = tokens.CreateToken(user) });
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

    /// <summary>
    /// Đổi email bước 1: gửi OTP tới EMAIL MỚI (chứng minh email đó là của mình).
    /// Cần mật khẩu hiện tại. Tài khoản Google / Zalo chưa có mật khẩu thì đặt mật khẩu trước.
    /// </summary>
    [Authorize]
    [HttpPost("me/email")]
    public async Task<IActionResult> RequestEmailChange(ChangeEmailRequest req)
    {
        var user = await db.Users.FindAsync(User.GetUserId());
        if (user == null) return Unauthorized();
        if (user.PasswordHash == null) return BadRequest(new { message = "Hãy đặt mật khẩu cho tài khoản trước khi đổi email" });
        if (req.Password == null || !BCrypt.Net.BCrypt.Verify(req.Password, user.PasswordHash))
            return BadRequest(new { message = "Mật khẩu không đúng" });
        var mail = req.NewEmail.Trim().ToLower();
        if (mail == user.Email) return BadRequest(new { message = "Email mới trùng email hiện tại" });
        if (await db.Users.AnyAsync(u => u.Email == mail)) return Conflict(new { message = "Email này đã được dùng cho tài khoản khác" });
        user.PendingEmail = mail;
        var devOtp = await IssueOtpAsync(user, "email", mail);
        return Ok(new { message = $"Đã gửi mã OTP tới {mail}", devOtp });
    }

    /// <summary>Đổi email bước 2: nhập OTP nhận ở email mới.</summary>
    [Authorize]
    [HttpPost("me/email/confirm")]
    public async Task<IActionResult> ConfirmEmailChange(ConfirmEmailChangeRequest req)
    {
        var user = await db.Users.FindAsync(User.GetUserId());
        if (user == null) return Unauthorized();
        if (user.PendingEmail == null || !await CheckOtpAsync(user, req.Otp, "email")) return BadRequest(new { message = OtpError(user) });
        if (await db.Users.AnyAsync(u => u.Email == user.PendingEmail && u.Id != user.Id))
            return Conflict(new { message = "Email này vừa được dùng cho tài khoản khác" });
        user.Email = user.PendingEmail;
        user.PendingEmail = null;
        user.IsEmailVerified = true;
        ClearOtp(user);
        await db.SaveChangesAsync();
        return Ok(UserDto.From(user));
    }

    /// <summary>
    /// Tự xóa tài khoản. Cần mật khẩu (nếu có) và gõ "XÓA".
    /// Đang làm trưởng nhóm thì phải xóa nhóm trước. Đã có đơn hàng / giao dịch thì ẩn danh thông tin
    /// (giữ lịch sử mua bán, chi tiêu của nhóm), chưa có gì thì xóa hẳn.
    /// </summary>
    [Authorize]
    [HttpDelete("me")]
    public async Task<IActionResult> DeleteAccount(DeleteAccountRequest req)
    {
        var uid = User.GetUserId();
        var user = await db.Users.FindAsync(uid);
        if (user == null) return Unauthorized();
        if (user.Role == Roles.Admin) return BadRequest(new { message = "Tài khoản Admin không tự xóa được" });
        if (user.PasswordHash != null && (req.Password == null || !BCrypt.Net.BCrypt.Verify(req.Password, user.PasswordHash)))
            return BadRequest(new { message = "Mật khẩu không đúng" });
        if ((req.Confirm ?? "").Trim().ToUpper() is not ("XÓA" or "XOA")) return BadRequest(new { message = "Hãy gõ chữ XÓA để xác nhận" });
        var owned = await db.Groups.Where(g => g.OwnerId == uid).Select(g => g.Name).ToListAsync();
        if (owned.Count > 0) return BadRequest(new { message = $"Bạn đang là trưởng nhóm: {string.Join(", ", owned)}. Hãy chuyển quyền trưởng nhóm hoặc xóa nhóm trước khi xóa tài khoản" });
        // Còn nợ / còn được nhận ở nhóm nào thì phải thanh toán xong, không thì khoản đó treo mãi
        var groupIds = await db.GroupMemberPeriods.Where(p => p.UserId == uid).Select(p => p.GroupId).Distinct().ToListAsync();
        var unsettled = new List<string>();
        foreach (var gid in groupIds)
        {
            var (balances, _) = await money.DebtsAsync(gid);
            var net = balances.FirstOrDefault(b => b.UserId == uid)?.Net ?? 0;
            if (Math.Abs(net) >= 1)
                unsettled.Add($"{await db.Groups.Where(g => g.Id == gid).Select(g => g.Name).FirstAsync()} ({(net > 0 ? "được nhận" : "còn nợ")} {OrderMoney.Money(Math.Abs(net))})");
        }
        if (unsettled.Count > 0)
            return BadRequest(new { message = $"Bạn còn công nợ chưa thanh toán: {string.Join(", ", unsettled)}. Hãy thanh toán xong trước khi xóa tài khoản" });

        var hasHistory = await db.Orders.AnyAsync(o => o.UserId == uid) || await db.GroupFundTransactions.AnyAsync(t => t.UserId == uid)
                         || await db.GroupExpenses.AnyAsync(e => e.PaidById == uid) || await db.GroupExpenseShares.AnyAsync(s => s.UserId == uid)
                         || await db.Settlements.AnyAsync(s => s.FromUserId == uid || s.ToUserId == uid)
                         || await db.GroupMemberPeriods.AnyAsync(p => p.UserId == uid); // từng ở nhóm: giữ để chia tiền cũ đúng
        db.Friendships.RemoveRange(db.Friendships.Where(f => f.RequesterId == uid || f.AddresseeId == uid));
        db.GroupMembers.RemoveRange(db.GroupMembers.Where(m => m.UserId == uid));
        await GroupMembership.LeaveAllAsync(db, uid); // giữ lịch sử để công nợ nhóm vẫn đúng
        db.CartItems.RemoveRange(db.CartItems.Where(c => c.UserId == uid));
        files.Delete(user.AvatarUrl);
        if (hasHistory)
        {
            user.FullName = "Người dùng đã xóa";
            user.Email = $"deleted_{uid}_{DateTime.Now:yyyyMMddHHmmss}@deleted.local";
            user.Phone = null; user.Address = null; user.AvatarUrl = null; user.PasswordHash = null; user.PendingEmail = null;
            user.Provider = "deleted";
            user.IsLocked = true;
            ClearOtp(user);
        }
        else
        {
            db.Users.Remove(user);
        }
        await db.SaveChangesAsync();
        return Ok(new { message = "Đã xóa tài khoản" });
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
    private async Task<string?> IssueOtpAsync(User user, string purpose, string? toEmail = null)
    {
        var otp = RandomNumberGenerator.GetInt32(0, 1_000_000).ToString("D6");
        user.OtpCode = otp;
        user.OtpPurpose = purpose;
        user.OtpExpiresAt = DateTime.Now.AddMinutes(10);
        user.OtpAttempts = 0;
        await db.SaveChangesAsync();
        await email.SendOtpAsync(toEmail ?? user.Email, otp, purpose);
        return email.IsConfigured ? null : otp;
    }

    private const int MaxOtpAttempts = 5;

    /// <summary>Kiểm tra OTP; sai thì đếm, sai quá 5 lần thì hủy mã (chống dò mã 6 số).</summary>
    private async Task<bool> CheckOtpAsync(User u, string otp, string purpose)
    {
        if (CheckOtp(u, otp, purpose)) return true;
        if (u.OtpCode != null && u.OtpPurpose == purpose)
        {
            u.OtpAttempts++;
            if (u.OtpAttempts >= MaxOtpAttempts) { u.OtpCode = null; u.OtpExpiresAt = null; }
            await db.SaveChangesAsync();
        }
        return false;
    }

    private static string OtpError(User u) => u.OtpCode == null && u.OtpAttempts >= MaxOtpAttempts
        ? $"Nhập sai quá {MaxOtpAttempts} lần, mã đã bị hủy. Hãy bấm gửi lại mã"
        : $"Mã OTP không đúng hoặc đã hết hạn (còn {MaxOtpAttempts - u.OtpAttempts} lần thử)";

    private static bool CheckOtp(User u, string otp, string purpose) =>
        u.OtpCode == otp.Trim() && u.OtpPurpose == purpose && u.OtpExpiresAt > DateTime.Now;

    private static void ClearOtp(User u)
    {
        u.OtpCode = null;
        u.OtpPurpose = null;
        u.OtpExpiresAt = null;
    }
}
