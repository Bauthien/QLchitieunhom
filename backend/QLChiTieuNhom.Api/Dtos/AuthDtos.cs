using System.ComponentModel.DataAnnotations;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Dtos;

public record RegisterRequest(
    [Required(ErrorMessage = "Vui lòng nhập họ tên")] string FullName,
    [Required, EmailAddress(ErrorMessage = "Email không hợp lệ")] string Email,
    [Required, MinLength(6, ErrorMessage = "Mật khẩu tối thiểu 6 ký tự")] string Password,
    string? Phone);

public record LoginRequest([Required] string Email, [Required] string Password);
/// <summary>Firebase ID token sau khi đăng nhập Google / Facebook.</summary>
public record SocialLoginRequest([Required] string IdToken);
public record VerifyEmailRequest([Required] string Email, [Required] string Otp);
public record ResendOtpRequest([Required] string Email, string Purpose = "verify");
public record ForgotPasswordRequest([Required, EmailAddress] string Email);
public record ResetPasswordRequest(
    [Required] string Email, [Required] string Otp,
    [Required, MinLength(6, ErrorMessage = "Mật khẩu tối thiểu 6 ký tự")] string NewPassword);
public record ChangePasswordRequest(
    string? CurrentPassword,
    [Required, MinLength(6, ErrorMessage = "Mật khẩu tối thiểu 6 ký tự")] string NewPassword);
public record ChangeEmailRequest([Required, EmailAddress(ErrorMessage = "Email không hợp lệ")] string NewEmail, string? Password);
public record ConfirmEmailChangeRequest([Required] string Otp);
/// <summary>Confirm: gõ chữ XÓA để xác nhận.</summary>
public record DeleteAccountRequest(string? Password, string? Confirm);
public record UpdateProfileRequest([Required] string FullName, string? Phone, string? Address);

public record UserDto(int Id, string FullName, string Email, string? Phone, string? Address, string? AvatarUrl,
    string Role, bool IsEmailVerified, bool IsLocked, string Provider, bool HasPassword, DateTime CreatedAt)
{
    public static UserDto From(User u) => new(u.Id, u.FullName, u.Email, u.Phone, u.Address, u.AvatarUrl,
        u.Role, u.IsEmailVerified, u.IsLocked, u.Provider, u.PasswordHash != null, u.CreatedAt);
}

public record AuthResponse(string Token, UserDto User);

// ===== Admin quản lý người dùng =====
public record CreateUserRequest(
    [Required] string FullName,
    [Required, EmailAddress] string Email,
    [Required, MinLength(6)] string Password,
    string? Phone,
    string Role = Roles.Member);
public record UpdateRoleRequest([Required] string Role);
public record UpdateLockRequest(bool IsLocked);
