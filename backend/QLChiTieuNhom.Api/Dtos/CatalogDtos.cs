using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Dtos;

public record CategoryDto(int Id, string Name, string? Description, string? ImageUrl, int ProductCount, DateTime CreatedAt);

public record ProductDto(int Id, string Name, string? Description, decimal Price, int Stock, string Unit,
    string? ImageUrl, int CategoryId, string CategoryName, DateTime CreatedAt, string? PreviousImageUrl = null)
{
    public static ProductDto From(Product p) => new(p.Id, p.Name, p.Description, p.Price, p.Stock, p.Unit,
        p.ImageUrl, p.CategoryId, p.Category?.Name ?? "", p.CreatedAt, p.PreviousImageUrl);
}

/// <summary>Form gửi lên khi thêm/sửa danh mục (multipart/form-data, có ảnh).</summary>
public class CategoryForm
{
    public string Name { get; set; } = "";
    public string? Description { get; set; }
    public IFormFile? Image { get; set; }
    /// <summary>Khi sửa: true = xóa ảnh hiện tại.</summary>
    public bool RemoveImage { get; set; }
}

/// <summary>Form gửi lên khi thêm/sửa sản phẩm (multipart/form-data, có ảnh).</summary>
public class ProductForm
{
    public string Name { get; set; } = "";
    public string? Description { get; set; }
    public decimal Price { get; set; }
    public int Stock { get; set; }
    public string Unit { get; set; } = "cái";
    public int CategoryId { get; set; }
    public IFormFile? Image { get; set; }
    /// <summary>Khi sửa: true = quay về ảnh trước lần đổi gần nhất (đổi chỗ ảnh hiện tại và ảnh cũ).</summary>
    public bool RestorePreviousImage { get; set; }
}
