using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Dtos;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>[ADMIN] Quản lý member và quản lý role người dùng.</summary>
[ApiController]
[Route("api/admin/users")]
[Authorize(Roles = Roles.Admin)]
public class AdminUsersController(AppDbContext db) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> GetAll(string? search, string? role, int page = 1, int pageSize = 10)
    {
        var q = db.Users.AsQueryable();
        if (!string.IsNullOrWhiteSpace(search))
            q = q.Where(u => u.FullName.Contains(search) || u.Email.Contains(search) || (u.Phone != null && u.Phone.Contains(search)));
        if (!string.IsNullOrWhiteSpace(role)) q = q.Where(u => u.Role == role);
        var paged = await q.OrderBy(u => u.Role).ThenByDescending(u => u.CreatedAt).ToPagedAsync(page, pageSize);
        return Ok(new PagedResult<UserDto>(paged.Items.Select(UserDto.From).ToList(), paged.Page, paged.PageSize, paged.TotalItems, paged.TotalPages));
    }

    [HttpPost]
    public async Task<IActionResult> Create(CreateUserRequest req)
    {
        if (!Roles.All.Contains(req.Role)) return BadRequest(new { message = "Role không hợp lệ" });
        var mail = req.Email.Trim().ToLower();
        if (await db.Users.AnyAsync(u => u.Email == mail)) return Conflict(new { message = "Email đã tồn tại" });
        var user = new User
        {
            FullName = req.FullName.Trim(), Email = mail, Phone = req.Phone, Role = req.Role,
            PasswordHash = BCrypt.Net.BCrypt.HashPassword(req.Password), IsEmailVerified = true,
        };
        db.Users.Add(user);
        await db.SaveChangesAsync();
        return Ok(UserDto.From(user));
    }

    [HttpPut("{id:int}/role")]
    public async Task<IActionResult> UpdateRole(int id, UpdateRoleRequest req)
    {
        if (!Roles.All.Contains(req.Role)) return BadRequest(new { message = "Role không hợp lệ" });
        if (id == User.GetUserId()) return BadRequest(new { message = "Không thể tự đổi role của chính mình" });
        var user = await db.Users.FindAsync(id);
        if (user == null) return NotFound(new { message = "Không tìm thấy người dùng" });
        user.Role = req.Role;
        await db.SaveChangesAsync();
        return Ok(UserDto.From(user));
    }

    [HttpPut("{id:int}/lock")]
    public async Task<IActionResult> UpdateLock(int id, UpdateLockRequest req)
    {
        if (id == User.GetUserId()) return BadRequest(new { message = "Không thể tự khóa tài khoản của mình" });
        var user = await db.Users.FindAsync(id);
        if (user == null) return NotFound(new { message = "Không tìm thấy người dùng" });
        user.IsLocked = req.IsLocked;
        await db.SaveChangesAsync();
        return Ok(UserDto.From(user));
    }

    [HttpDelete("{id:int}")]
    public async Task<IActionResult> Delete(int id)
    {
        if (id == User.GetUserId()) return BadRequest(new { message = "Không thể xóa chính mình" });
        var user = await db.Users.FindAsync(id);
        if (user == null) return NotFound(new { message = "Không tìm thấy người dùng" });
        if (await db.Orders.AnyAsync(o => o.UserId == id))
            return Conflict(new { message = "Người dùng đã có đơn hàng, không thể xóa. Hãy khóa tài khoản thay thế." });
        if (await db.Groups.AnyAsync(g => g.OwnerId == id))
            return Conflict(new { message = "Người dùng đang là trưởng nhóm, không thể xóa." });
        if (await db.GroupFundTransactions.AnyAsync(t => t.UserId == id))
            return Conflict(new { message = "Người dùng đã có giao dịch quỹ nhóm, không thể xóa. Hãy khóa tài khoản thay thế." });
        if (await db.GroupMemberPeriods.AnyAsync(p => p.UserId == id))
            return Conflict(new { message = "Người dùng đã từng tham gia nhóm chi tiêu (còn công nợ, lịch sử chia tiền), không thể xóa. Hãy khóa tài khoản thay thế." });
        db.Friendships.RemoveRange(db.Friendships.Where(f => f.RequesterId == id || f.AddresseeId == id));
        db.Users.Remove(user);
        await db.SaveChangesAsync();
        return Ok(new { message = "Đã xóa người dùng" });
    }
}
