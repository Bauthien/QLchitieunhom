using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Dtos;
using QLChiTieuNhom.Api.Models;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>
/// Danh mục sản phẩm.
/// GET: ai cũng xem được (trang chủ). POST/PUT/DELETE: chỉ ADMIN.
/// </summary>
[ApiController]
[Route("api/categories")]
public class CategoriesController(AppDbContext db, FileStorageService files, RealtimeNotifier realtime) : ControllerBase
{
    private const string Folder = "categories";

    [HttpGet]
    public async Task<IActionResult> GetAll(string? search)
    {
        var q = db.Categories.AsQueryable();
        if (!string.IsNullOrWhiteSpace(search)) q = q.Where(c => c.Name.Contains(search));
        var list = await q.OrderBy(c => c.Id)
            .Select(c => new CategoryDto(c.Id, c.Name, c.Description, c.ImageUrl, c.Products.Count, c.CreatedAt))
            .ToListAsync();
        return Ok(list);
    }

    [HttpGet("{id:int}")]
    public async Task<IActionResult> Get(int id)
    {
        var c = await db.Categories.Where(x => x.Id == id)
            .Select(c => new CategoryDto(c.Id, c.Name, c.Description, c.ImageUrl, c.Products.Count, c.CreatedAt))
            .FirstOrDefaultAsync();
        return c == null ? NotFound(new { message = "Không tìm thấy danh mục" }) : Ok(c);
    }

    [Authorize(Roles = Roles.Admin)]
    [HttpPost]
    public async Task<IActionResult> Create([FromForm] CategoryForm form)
    {
        var error = await ValidateAsync(form, null);
        if (error != null) return BadRequest(new { message = error });

        var cat = new Category { Name = form.Name.Trim(), Description = form.Description };
        if (form.Image != null) cat.ImageUrl = await files.SaveImageAsync(form.Image, Folder);
        db.Categories.Add(cat);
        await db.SaveChangesAsync();
        await realtime.CatalogChanged("category");
        return Ok(new CategoryDto(cat.Id, cat.Name, cat.Description, cat.ImageUrl, 0, cat.CreatedAt));
    }

    [Authorize(Roles = Roles.Admin)]
    [HttpPut("{id:int}")]
    public async Task<IActionResult> Update(int id, [FromForm] CategoryForm form)
    {
        var cat = await db.Categories.FindAsync(id);
        if (cat == null) return NotFound(new { message = "Không tìm thấy danh mục" });
        var error = await ValidateAsync(form, id);
        if (error != null) return BadRequest(new { message = error });

        cat.Name = form.Name.Trim();
        cat.Description = form.Description;
        if (form.Image != null)
        {
            // Upload ảnh mới => xóa ảnh cũ
            var newUrl = await files.SaveImageAsync(form.Image, Folder);
            files.Delete(cat.ImageUrl);
            cat.ImageUrl = newUrl;
        }
        else if (form.RemoveImage)
        {
            files.Delete(cat.ImageUrl);
            cat.ImageUrl = null;
        }
        await db.SaveChangesAsync();
        await realtime.CatalogChanged("category");
        var count = await db.Products.CountAsync(p => p.CategoryId == id);
        return Ok(new CategoryDto(cat.Id, cat.Name, cat.Description, cat.ImageUrl, count, cat.CreatedAt));
    }

    [Authorize(Roles = Roles.Admin)]
    [HttpDelete("{id:int}")]
    public async Task<IActionResult> Delete(int id)
    {
        var cat = await db.Categories.FindAsync(id);
        if (cat == null) return NotFound(new { message = "Không tìm thấy danh mục" });

        // Kiểm tra danh mục còn sản phẩm trước khi xóa
        var count = await db.Products.CountAsync(p => p.CategoryId == id);
        if (count > 0)
            return Conflict(new { message = $"Danh mục đang có {count} sản phẩm, không thể xóa. Hãy xóa hoặc chuyển sản phẩm sang danh mục khác trước." });

        files.Delete(cat.ImageUrl); // xóa ảnh kèm theo
        db.Categories.Remove(cat);
        await db.SaveChangesAsync();
        await realtime.CatalogChanged("category");
        return Ok(new { message = "Đã xóa danh mục" });
    }

    private async Task<string?> ValidateAsync(CategoryForm form, int? id)
    {
        if (string.IsNullOrWhiteSpace(form.Name)) return "Vui lòng nhập tên danh mục";
        var name = form.Name.Trim();
        if (await db.Categories.AnyAsync(c => c.Name == name && c.Id != id)) return "Tên danh mục đã tồn tại";
        return null;
    }
}
