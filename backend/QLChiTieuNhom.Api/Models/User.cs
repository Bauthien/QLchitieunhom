namespace QLChiTieuNhom.Api.Models;

/// <summary>Hai vai trò của hệ thống.</summary>
public static class Roles
{
    public const string Admin = "Admin";
    public const string Member = "Member";
    public static readonly string[] All = [Admin, Member];
}

/// <summary>Bảng Users: tài khoản người dùng.</summary>
public class User
{
    public int Id { get; set; }
    public string FullName { get; set; } = "";
    public string Email { get; set; } = "";
    /// <summary>Null nếu tài khoản chỉ đăng nhập bằng Google.</summary>
    public string? PasswordHash { get; set; }
    public string? Phone { get; set; }
    public string? Address { get; set; }
    public string? AvatarUrl { get; set; }
    public string Role { get; set; } = Roles.Member;
    public bool IsEmailVerified { get; set; }
    public bool IsLocked { get; set; }
    /// <summary>local | google</summary>
    public string Provider { get; set; } = "local";

    // Mã OTP dùng cho xác thực email / quên mật khẩu
    public string? OtpCode { get; set; }
    public string? OtpPurpose { get; set; }
    public DateTime? OtpExpiresAt { get; set; }
    /// <summary>Số lần nhập sai OTP hiện tại; sai quá 5 lần thì mã bị hủy, phải gửi mã mới.</summary>
    public int OtpAttempts { get; set; }
    /// <summary>Tăng mỗi lần đổi / đặt lại mật khẩu: token cũ (mang số cũ) hết hiệu lực.</summary>
    public int TokenVersion { get; set; }
    /// <summary>Email mới đang chờ xác nhận OTP (đổi email).</summary>
    public string? PendingEmail { get; set; }
    /// <summary>Ngân sách chi tiêu cá nhân mỗi tháng (0 = không đặt).</summary>
    public decimal PersonalMonthlyBudget { get; set; }
    /// <summary>Mốc cảnh báo ngân sách cá nhân đã báo gần nhất (VD "2026-11-80") để không báo lặp.</summary>
    public string? PersonalBudgetAlert { get; set; }

    public DateTime CreatedAt { get; set; } = DateTime.Now;

    public ICollection<Order> Orders { get; set; } = [];
}
