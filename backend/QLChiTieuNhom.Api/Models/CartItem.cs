namespace QLChiTieuNhom.Api.Models;

/// <summary>Bảng CartItems: giỏ hàng lưu trên server theo từng người dùng.</summary>
public class CartItem
{
    public int Id { get; set; }
    public int UserId { get; set; }
    public User? User { get; set; }
    public int ProductId { get; set; }
    public Product? Product { get; set; }
    public int Quantity { get; set; }
    public DateTime AddedAt { get; set; } = DateTime.Now;
}
