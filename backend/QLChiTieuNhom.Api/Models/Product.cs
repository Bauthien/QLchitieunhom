namespace QLChiTieuNhom.Api.Models;

/// <summary>Bảng Products: sản phẩm thuộc một danh mục.</summary>
public class Product
{
    public int Id { get; set; }
    public string Name { get; set; } = "";
    public string? Description { get; set; }
    public decimal Price { get; set; }
    public int Stock { get; set; }
    public string Unit { get; set; } = "cái";
    public string? ImageUrl { get; set; }
    /// <summary>Ảnh trước lần đổi gần nhất, giữ lại để quay về nếu ảnh mới không ưng.</summary>
    public string? PreviousImageUrl { get; set; }
    public int CategoryId { get; set; }
    public Category? Category { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    public DateTime? UpdatedAt { get; set; }
}
