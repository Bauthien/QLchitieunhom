namespace QLChiTieuNhom.Api.Models;

/// <summary>Bảng Groups: nhóm mua chung (phòng trọ, CLB, lớp...).</summary>
public class Group
{
    public int Id { get; set; }
    public string Name { get; set; } = "";
    public string? Description { get; set; }
    public string InviteCode { get; set; } = "";
    /// <summary>Ngân sách chi tiêu mỗi tháng của nhóm (0 = không giới hạn).</summary>
    public decimal MonthlyBudget { get; set; }
    /// <summary>Số dư quỹ chung của nhóm (thành viên nạp vào, đơn "Thanh toán bằng quỹ nhóm" trừ ra).</summary>
    public decimal FundBalance { get; set; }
    /// <summary>Ngân sách mỗi tuần (0 = không đặt).</summary>
    public decimal WeeklyBudget { get; set; }
    public string? AvatarUrl { get; set; }
    /// <summary>Thời gian hoạt động của nhóm (VD: chuyến du lịch 3 ngày). Không bắt buộc.</summary>
    public DateTime? StartDate { get; set; }
    public DateTime? EndDate { get; set; }
    public int OwnerId { get; set; }
    public User? Owner { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;

    public ICollection<GroupMember> Members { get; set; } = [];
    public ICollection<Order> Orders { get; set; } = [];
}

/// <summary>Bảng GroupMembers: thành viên của nhóm.</summary>
public class GroupMember
{
    public int GroupId { get; set; }
    public Group? Group { get; set; }
    public int UserId { get; set; }
    public User? User { get; set; }
    public DateTime JoinedAt { get; set; } = DateTime.Now;
    /// <summary>Phó nhóm: được sửa nhóm, ngân sách, thêm / xóa thành viên, sửa khoản chi của người khác.</summary>
    public bool IsCoAdmin { get; set; }
}

/// <summary>
/// Bảng GroupMemberPeriods: lịch sử ở trong nhóm (vào lúc nào, rời lúc nào). Rời rồi vào lại thì thêm một dòng mới.
/// Dùng để chia đơn hàng đúng người có mặt lúc đặt, và giữ nguyên công nợ của người đã rời / bị xóa khỏi nhóm.
/// </summary>
public class GroupMemberPeriod
{
    public int Id { get; set; }
    public int GroupId { get; set; }
    public Group? Group { get; set; }
    public int UserId { get; set; }
    public User? User { get; set; }
    public DateTime JoinedAt { get; set; } = DateTime.Now;
    public DateTime? LeftAt { get; set; }
}

public static class FundTxType
{
    public const string TopUp = "TopUp";       // thành viên nạp quỹ
    public const string Payment = "Payment";   // trả đơn hàng bằng quỹ
    public const string Refund = "Refund";     // đơn bị hủy / trả hàng: tiền quay lại quỹ
    public const string Withdraw = "Withdraw"; // trả lại tiền quỹ còn lại cho người đã nạp
}

/// <summary>Bảng GroupFundTransactions: lịch sử thu chi của quỹ nhóm.</summary>
public class GroupFundTransaction
{
    public int Id { get; set; }
    public string Code { get; set; } = "";
    public int GroupId { get; set; }
    public Group? Group { get; set; }
    public int UserId { get; set; }
    public User? User { get; set; }
    public string Type { get; set; } = FundTxType.TopUp;
    /// <summary>Luôn là số dương; Type cho biết cộng hay trừ quỹ.</summary>
    public decimal Amount { get; set; }
    /// <summary>Pending (chờ chuyển khoản) / Completed</summary>
    public string Status { get; set; } = "Completed";
    public int? OrderId { get; set; }
    public string? Note { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    public DateTime? CompletedAt { get; set; }
}
