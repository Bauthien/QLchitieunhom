using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Data;

namespace QLChiTieuNhom.Api.Common;

/// <summary>
/// Mỗi request đã đăng nhập: đọc lại role và trạng thái khóa từ database.
/// Nhờ vậy admin đổi role / khóa tài khoản thì có hiệu lực ngay, không phải chờ token hết hạn.
/// </summary>
public class CurrentUserMiddleware(RequestDelegate next)
{
    public async Task InvokeAsync(HttpContext ctx, AppDbContext db)
    {
        if (ctx.User.Identity?.IsAuthenticated == true)
        {
            var id = ctx.User.GetUserId();
            var info = await db.Users.Where(u => u.Id == id)
                .Select(u => new { u.Role, u.IsLocked }).FirstOrDefaultAsync();
            if (info == null || info.IsLocked)
            {
                ctx.Response.StatusCode = StatusCodes.Status401Unauthorized;
                await ctx.Response.WriteAsJsonAsync(new { message = info == null ? "Tài khoản không tồn tại" : "Tài khoản đã bị khóa" });
                return;
            }
            var identity = (ClaimsIdentity)ctx.User.Identity;
            foreach (var c in identity.FindAll(ClaimTypes.Role).ToList()) identity.RemoveClaim(c);
            identity.AddClaim(new Claim(ClaimTypes.Role, info.Role));
        }
        await next(ctx);
    }
}
