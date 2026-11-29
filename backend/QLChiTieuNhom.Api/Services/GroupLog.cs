using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Services;

/// <summary>Ghi nhật ký hoạt động nhóm. Chỉ thêm vào DbContext, lưu cùng SaveChanges của thao tác chính.</summary>
public static class GroupLog
{
    public static void Add(AppDbContext db, int groupId, int? userId, string action) =>
        db.GroupActivities.Add(new GroupActivity { GroupId = groupId, UserId = userId, Action = action });
}
