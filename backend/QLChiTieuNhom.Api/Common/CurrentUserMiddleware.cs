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
                .Select(u => new { u.Role, u.IsLocked, u.TokenVersion }).FirstOrDefaultAsync();
            if (info == null || info.IsLocked)
            {
                ctx.Response.StatusCode = StatusCodes.Status401Unauthorized;
                await ctx.Response.WriteAsJsonAsync(new { message = info == null ? "Tài khoản không tồn tại" : "Tài khoản đã bị khóa" });
                return;
            }
            // Đã đổi / đặt lại mật khẩu sau khi token này được cấp: buộc đăng nhập lại
            var tv = ctx.User.FindFirst(QLChiTieuNhom.Api.Services.TokenService.TokenVersionClaim)?.Value ?? "0";
            if (tv != info.TokenVersion.ToString())
            {
                ctx.Response.StatusCode = StatusCodes.Status401Unauthorized;
                await ctx.Response.WriteAsJsonAsync(new { message = "Mật khẩu đã được đổi, vui lòng đăng nhập lại" });
                return;
            }
            var identity = (ClaimsIdentity)ctx.User.Identity;
            foreach (var c in identity.FindAll(ClaimTypes.Role).ToList()) identity.RemoveClaim(c);
            identity.AddClaim(new Claim(ClaimTypes.Role, info.Role));
        }
        await next(ctx);
    }
}
