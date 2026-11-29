using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Services;

/// <summary>
/// Ghi lịch sử vào / rời nhóm (bảng GroupMemberPeriods). Gọi cùng lúc với thêm / xóa GroupMembers,
/// lưu chung một lần SaveChanges.
/// </summary>
public static class GroupMembership
{
    public static void Join(AppDbContext db, int groupId, int userId) =>
        db.GroupMemberPeriods.Add(new GroupMemberPeriod { GroupId = groupId, UserId = userId, JoinedAt = DateTime.Now });

    public static void Join(AppDbContext db, Group group, int userId) =>
        db.GroupMemberPeriods.Add(new GroupMemberPeriod { Group = group, UserId = userId, JoinedAt = DateTime.Now });

    /// <summary>Đóng khoảng đang mở: người này rời nhóm (hoặc bị xóa khỏi nhóm) từ bây giờ.</summary>
    public static async Task LeaveAsync(AppDbContext db, int groupId, int userId)
    {
        foreach (var p in await db.GroupMemberPeriods.Where(p => p.GroupId == groupId && p.UserId == userId && p.LeftAt == null).ToListAsync())
            p.LeftAt = DateTime.Now;
    }

    /// <summary>Đóng mọi khoảng đang mở của một người (xóa tài khoản).</summary>
    public static async Task LeaveAllAsync(AppDbContext db, int userId)
    {
        foreach (var p in await db.GroupMemberPeriods.Where(p => p.UserId == userId && p.LeftAt == null).ToListAsync())
            p.LeftAt = DateTime.Now;
    }
}
