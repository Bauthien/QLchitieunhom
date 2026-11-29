using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Dtos;
using QLChiTieuNhom.Api.Models;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>
/// Sản phẩm.
/// GET (có phân trang, lọc theo danh mục, tìm kiếm, liên quan): ai cũng xem được.
/// POST/PUT/DELETE: chỉ ADMIN.
/// </summary>
[ApiController]
[Route("api/products")]
public class ProductsController(AppDbContext db, FileStorageService files, RealtimeNotifier realtime) : ControllerBase
{
    private const string Folder = "products";

    /// <param name="sort">newest | price_asc | price_desc | name</param>
    [HttpGet]
    public async Task<IActionResult> GetAll(int? categoryId, string? search, string sort = "newest", int page = 1, int pageSize = 10)
    {
        var q = db.Products.Include(p => p.Category).AsQueryable();
        if (categoryId.HasValue) q = q.Where(p => p.CategoryId == categoryId);
        if (!string.IsNullOrWhiteSpace(search))
        {
            var s = search.Trim();
            q = q.Where(p => p.Name.Contains(s) || (p.Description != null && p.Description.Contains(s)) || p.Category!.Name.Contains(s));
        }
        q = sort switch
        {
            "price_asc" => q.OrderBy(p => p.Price),
            "price_desc" => q.OrderByDescending(p => p.Price),
            "name" => q.OrderBy(p => p.Name),
            _ => q.OrderByDescending(p => p.CreatedAt).ThenByDescending(p => p.Id),
        };
        return Ok(await ToDtoPage(q, page, pageSize));
    }

    [HttpGet("{id:int}")]
    public async Task<IActionResult> Get(int id)
    {
        var p = await db.Products.Include(x => x.Category).FirstOrDefaultAsync(x => x.Id == id);
        return p == null ? NotFound(new { message = "Không tìm thấy sản phẩm" }) : Ok(ProductDto.From(p));
    }

    /// <summary>Sản phẩm liên quan: cùng danh mục, khác sản phẩm hiện tại (có phân trang).</summary>
    [HttpGet("{id:int}/related")]
    public async Task<IActionResult> Related(int id, int page = 1, int pageSize = 6)
    {
        var p = await db.Products.FindAsync(id);
        if (p == null) return NotFound(new { message = "Không tìm thấy sản phẩm" });
        var q = db.Products.Include(x => x.Category)
            .Where(x => x.CategoryId == p.CategoryId && x.Id != id)
            .OrderByDescending(x => x.CreatedAt);
        return Ok(await ToDtoPage(q, page, pageSize));
    }

    [Authorize(Roles = Roles.Admin)]
    [HttpPost]
    public async Task<IActionResult> Create([FromForm] ProductForm form)
    {
        var error = await ValidateAsync(form);
        if (error != null) return BadRequest(new { message = error });
        if (form.Image == null) return BadRequest(new { message = "Vui lòng chọn hình ảnh sản phẩm" });

        var p = new Product();
        Apply(p, form);
        p.ImageUrl = await files.SaveImageAsync(form.Image, Folder);
        db.Products.Add(p);
        await db.SaveChangesAsync();
        await realtime.CatalogChanged("product");
        await db.Entry(p).Reference(x => x.Category).LoadAsync();
        return Ok(ProductDto.From(p));
    }

    [Authorize(Roles = Roles.Admin)]
    [HttpPut("{id:int}")]
    public async Task<IActionResult> Update(int id, [FromForm] ProductForm form)
    {
        var p = await db.Products.FindAsync(id);
        if (p == null) return NotFound(new { message = "Không tìm thấy sản phẩm" });
        var error = await ValidateAsync(form);
        if (error != null) return BadRequest(new { message = error });

        Apply(p, form);
        p.UpdatedAt = DateTime.Now;
        if (form.Image != null)
        {
            // Có ảnh mới => giữ ảnh đang dùng làm "ảnh trước" để quay lại được; ảnh trước nữa thì xóa
            var newUrl = await files.SaveImageAsync(form.Image, Folder);
            files.Delete(p.PreviousImageUrl);
            p.PreviousImageUrl = p.ImageUrl;
            p.ImageUrl = newUrl;
        }
        else if (form.RestorePreviousImage && p.PreviousImageUrl != null)
        {
            // Quay về ảnh cũ: đổi chỗ, ảnh vừa thay thành "ảnh trước" (bấm lần nữa để dùng lại)
            (p.ImageUrl, p.PreviousImageUrl) = (p.PreviousImageUrl, p.ImageUrl);
        }
        await db.SaveChangesAsync();
        await realtime.CatalogChanged("product");
        await db.Entry(p).Reference(x => x.Category).LoadAsync();
        return Ok(ProductDto.From(p));
    }

    [Authorize(Roles = Roles.Admin)]
    [HttpDelete("{id:int}")]
    public async Task<IActionResult> Delete(int id)
    {
        var p = await db.Products.FindAsync(id);
        if (p == null) return NotFound(new { message = "Không tìm thấy sản phẩm" });

        // Kiểm tra sản phẩm đã có trong đơn hàng chưa
        var orderCount = await db.OrderItems.Where(i => i.ProductId == id).Select(i => i.OrderId).Distinct().CountAsync();
        if (orderCount > 0)
            return Conflict(new { message = $"Sản phẩm đã có trong {orderCount} đơn hàng, không thể xóa. Bạn có thể đặt tồn kho = 0 để ngừng bán." });

        files.Delete(p.ImageUrl); // xóa hình ảnh kèm theo
        files.Delete(p.PreviousImageUrl);
        db.Products.Remove(p);    // CartItems liên quan tự xóa (cascade)
        await db.SaveChangesAsync();
        await realtime.CatalogChanged("product");
        return Ok(new { message = "Đã xóa sản phẩm" });
    }

    private static async Task<PagedResult<ProductDto>> ToDtoPage(IQueryable<Product> q, int page, int pageSize)
    {
        var paged = await q.ToPagedAsync(page, pageSize);
        return new PagedResult<ProductDto>(paged.Items.Select(ProductDto.From).ToList(), paged.Page, paged.PageSize, paged.TotalItems, paged.TotalPages);
    }

    private static void Apply(Product p, ProductForm f)
    {
        p.Name = f.Name.Trim();
        p.Description = f.Description;
        p.Price = f.Price;
        p.Stock = f.Stock;
        p.Unit = string.IsNullOrWhiteSpace(f.Unit) ? "cái" : f.Unit.Trim();
        p.CategoryId = f.CategoryId;
    }

    private async Task<string?> ValidateAsync(ProductForm f)
    {
        if (string.IsNullOrWhiteSpace(f.Name)) return "Vui lòng nhập tên sản phẩm";
        if (f.Price <= 0) return "Giá phải lớn hơn 0";
        if (f.Stock < 0) return "Tồn kho không được âm";
        if (!await db.Categories.AnyAsync(c => c.Id == f.CategoryId)) return "Danh mục không tồn tại";
        return null;
    }
}
