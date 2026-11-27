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
}
