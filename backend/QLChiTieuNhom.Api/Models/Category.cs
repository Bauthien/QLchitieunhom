namespace QLChiTieuNhom.Api.Models;

/// <summary>Bảng Categories: danh mục sản phẩm (admin quản lý).</summary>
public class Category
{
    public int Id { get; set; }
    public string Name { get; set; } = "";
    public string? Description { get; set; }
    public string? ImageUrl { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;

    public ICollection<Product> Products { get; set; } = [];
}
