using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Dtos;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>[MEMBER] Giỏ hàng của người dùng đang đăng nhập.</summary>
[ApiController]
[Route("api/cart")]
[Authorize]
public class CartController(AppDbContext db) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> Get() => Ok(await BuildCartAsync(User.GetUserId()));

    /// <summary>Số lượng sản phẩm hiển thị trên icon giỏ hàng.</summary>
    [HttpGet("count")]
    public async Task<IActionResult> Count()
    {
        var uid = User.GetUserId();
        var count = await db.CartItems.Where(c => c.UserId == uid).SumAsync(c => (int?)c.Quantity) ?? 0;
        return Ok(new { count });
    }

    [HttpPost]
    public async Task<IActionResult> Add(AddToCartRequest req)
    {
        if (req.Quantity < 1) return BadRequest(new { message = "Số lượng không hợp lệ" });
        var uid = User.GetUserId();
        var product = await db.Products.FindAsync(req.ProductId);
        if (product == null) return NotFound(new { message = "Sản phẩm không tồn tại" });

        var item = await db.CartItems.FirstOrDefaultAsync(c => c.UserId == uid && c.ProductId == req.ProductId);
        var newQty = (item?.Quantity ?? 0) + req.Quantity;
        if (newQty > product.Stock)
            return BadRequest(new { message = product.Stock == 0 ? "Sản phẩm đã hết hàng" : $"Chỉ còn {product.Stock} {product.Unit} trong kho" });

        if (item == null) db.CartItems.Add(new CartItem { UserId = uid, ProductId = req.ProductId, Quantity = req.Quantity });
        else item.Quantity = newQty;
        await db.SaveChangesAsync();
        return Ok(await BuildCartAsync(uid));
    }

    [HttpPut("{itemId:int}")]
    public async Task<IActionResult> Update(int itemId, UpdateCartRequest req)
    {
        var uid = User.GetUserId();
        var item = await db.CartItems.Include(c => c.Product).FirstOrDefaultAsync(c => c.Id == itemId && c.UserId == uid);
        if (item == null) return NotFound(new { message = "Không tìm thấy sản phẩm trong giỏ" });
        if (req.Quantity < 1) return BadRequest(new { message = "Số lượng tối thiểu là 1" });
        if (req.Quantity > item.Product!.Stock) return BadRequest(new { message = $"Chỉ còn {item.Product.Stock} {item.Product.Unit} trong kho" });
        item.Quantity = req.Quantity;
        await db.SaveChangesAsync();
        return Ok(await BuildCartAsync(uid));
    }

    [HttpDelete("{itemId:int}")]
    public async Task<IActionResult> Remove(int itemId)
    {
        var uid = User.GetUserId();
        var item = await db.CartItems.FirstOrDefaultAsync(c => c.Id == itemId && c.UserId == uid);
        if (item == null) return NotFound(new { message = "Không tìm thấy sản phẩm trong giỏ" });
        db.CartItems.Remove(item);
        await db.SaveChangesAsync();
        return Ok(await BuildCartAsync(uid));
    }

    [HttpDelete]
    public async Task<IActionResult> Clear()
    {
        var uid = User.GetUserId();
        await db.CartItems.Where(c => c.UserId == uid).ExecuteDeleteAsync();
        return Ok(await BuildCartAsync(uid));
    }

    private async Task<CartDto> BuildCartAsync(int uid)
    {
        var items = await db.CartItems.Where(c => c.UserId == uid).OrderByDescending(c => c.AddedAt)
            .Select(c => new CartItemDto(c.Id, c.ProductId, c.Product!.Name, c.Product.ImageUrl, c.Product.Price,
                c.Quantity, c.Product.Stock, c.Product.Unit, c.Product.Price * c.Quantity))
            .ToListAsync();
        return new CartDto(items, items.Sum(i => i.Quantity), items.Sum(i => i.LineTotal));
    }
}
