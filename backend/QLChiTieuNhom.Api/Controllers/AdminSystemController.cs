using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using QLChiTieuNhom.Api.Models;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>[ADMIN] Cập nhật bản web đang chia sẻ từ mã nguồn mới trên máy chủ.</summary>
[ApiController]
[Route("api/admin/system")]
[Authorize(Roles = Roles.Admin)]
public class AdminSystemController(WebUpdateService updater) : ControllerBase
{
    [HttpGet("update")]
    public IActionResult Status() => Ok(updater.Status());

    public record UpdateRequest(string Mode);

    /// <summary>Mode: "web" (chỉ dựng lại app) hoặc "backend" (dựng lại cả server).</summary>
    [HttpPost("update")]
    public IActionResult Start(UpdateRequest req)
    {
        var error = updater.Start(req.Mode);
        return error == null ? Ok(updater.Status()) : BadRequest(new { message = error });
    }
}
