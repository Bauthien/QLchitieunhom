using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Services;

var builder = WebApplication.CreateBuilder(args);
// Mật khẩu email và các cấu hình riêng của máy: appsettings.Local.json (không đưa lên Git)
builder.Configuration.AddJsonFile("appsettings.Local.json", optional: true, reloadOnChange: true);
builder.Configuration.AddEnvironmentVariables(); // biến môi trường vẫn được ưu tiên hơn tệp Local (VD: chạy thử tắt SMTP)
var config = builder.Configuration;

// ===== Database: SQL Server =====
builder.Services.AddDbContext<AppDbContext>(o => o.UseSqlServer(config.GetConnectionString("Default")));

// ===== Xác thực JWT + phân quyền theo Role =====
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(o =>
    {
        o.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            ValidIssuer = config["Jwt:Issuer"],
            ValidAudience = config["Jwt:Audience"],
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(config["Jwt:Key"]!)),
        };
        o.Events = new JwtBearerEvents
        {
            // SignalR qua WebSocket không gửi được header Authorization: token đi theo query ?access_token=
            OnMessageReceived = ctx =>
            {
                var token = ctx.Request.Query["access_token"];
                if (!string.IsNullOrEmpty(token) && ctx.HttpContext.Request.Path.StartsWithSegments("/hubs")) ctx.Token = token;
                return Task.CompletedTask;
            },
            OnChallenge = async ctx =>
            {
                ctx.HandleResponse();
                ctx.Response.StatusCode = 401;
                await ctx.Response.WriteAsJsonAsync(new { message = "Vui lòng đăng nhập" });
            },
            OnForbidden = async ctx =>
            {
                ctx.Response.StatusCode = 403;
                await ctx.Response.WriteAsJsonAsync(new { message = "Bạn không có quyền thực hiện chức năng này" });
            },
        };
    });
builder.Services.AddAuthorization();

// ===== CORS: cho phép Flutter Web gọi API =====
builder.Services.AddCors(o => o.AddDefaultPolicy(p => p.AllowAnyOrigin().AllowAnyHeader().AllowAnyMethod()));

builder.Services.AddControllers();
builder.Services.AddSignalR(); // realtime: đơn hàng, nhóm cập nhật ngay trên mọi máy
builder.Services.AddScoped<RealtimeNotifier>();
builder.Services.AddScoped<NotificationService>();
builder.Services.AddScoped<GroupMoney>();
builder.Services.AddMemoryCache();   // lưu tạm phiên đăng nhập Zalo
builder.Services.AddHttpClient();    // gọi API của Zalo
builder.Services.AddScoped<TokenService>();
builder.Services.AddScoped<EmailService>();
builder.Services.AddScoped<FileStorageService>();
builder.Services.AddScoped<PaymentQrService>();
builder.Services.AddSingleton<FirebaseTokenValidator>();
builder.Services.AddSingleton<WebUpdateService>();

var app = builder.Build();

// Xuất script tạo bảng ra file .sql (để mở bằng SSMS / đưa vào báo cáo):
//   dotnet run -- --export-sql ../../database/QLChiTieuNhomDB.sql
var exportIdx = Array.IndexOf(args, "--export-sql");
if (exportIdx >= 0)
{
    using var scope = app.Services.CreateScope();
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    var path = args.ElementAtOrDefault(exportIdx + 1) ?? "QLChiTieuNhomDB.sql";
    await File.WriteAllTextAsync(path, db.Database.GenerateCreateScript());
    Console.WriteLine($"Đã xuất script SQL ra: {Path.GetFullPath(path)}");
    return;
}

// Tự tạo database + dữ liệu mẫu khi chạy lần đầu
using (var scope = app.Services.CreateScope())
{
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    await DbSeeder.SeedAsync(db);
}

// Trả lỗi dạng { message } cho mọi exception chưa bắt
app.UseExceptionHandler(e => e.Run(async ctx =>
{
    var ex = ctx.Features.Get<Microsoft.AspNetCore.Diagnostics.IExceptionHandlerFeature>()?.Error;
    ctx.Response.StatusCode = ex is InvalidOperationException ? 400 : 500;
    await ctx.Response.WriteAsJsonAsync(new { message = ex is InvalidOperationException ? ex.Message : "Lỗi máy chủ: " + ex?.Message });
}));

app.UseCors();
// Dữ liệu API luôn mới: cấm trình duyệt / proxy lưu tạm (tránh màn hình hiện trạng thái đơn cũ)
app.Use(async (ctx, next) =>
{
    if (ctx.Request.Path.StartsWithSegments("/api")) ctx.Response.Headers.CacheControl = "no-store";
    await next();
});
// Có bản web của app trong wwwroot (chạy chia_se_web.bat) thì "/" mở luôn app
var webIndex = Path.Combine(app.Environment.WebRootPath ?? "", "index.html");
var hasWebApp = File.Exists(webIndex);
if (hasWebApp) app.UseDefaultFiles();
app.UseStaticFiles(new StaticFileOptions
{
    // Bản web có thể được cập nhật bất cứ lúc nào: bắt trình duyệt hỏi lại server (ảnh uploads vẫn cache)
    OnPrepareResponse = ctx =>
    {
        if (!ctx.Context.Request.Path.StartsWithSegments("/uploads"))
            ctx.Context.Response.Headers.CacheControl = "no-cache";
    },
}); // phục vụ ảnh trong wwwroot/uploads và bản web của app
app.UseAuthentication();
app.UseMiddleware<CurrentUserMiddleware>();
app.UseAuthorization();
app.MapControllers();
app.MapHub<QLChiTieuNhom.Api.Hubs.AppHub>("/hubs/app");
app.MapGet("/api", () => Results.Ok(new { app = "QL Chi Tiêu Nhóm API", status = "running" }));
if (hasWebApp)
{
    // Đường dẫn không phải /api, không phải tệp -> trả index.html để app web tự xử lý
    app.MapFallback(async ctx =>
    {
        if (ctx.Request.Path.StartsWithSegments("/api")) { ctx.Response.StatusCode = 404; return; }
        ctx.Response.ContentType = "text/html; charset=utf-8";
        ctx.Response.Headers.CacheControl = "no-cache";
        await ctx.Response.SendFileAsync(webIndex);
    });
}
else
{
    app.MapGet("/", () => Results.Ok(new { app = "QL Chi Tiêu Nhóm API", status = "running" }));
}

app.Run();
