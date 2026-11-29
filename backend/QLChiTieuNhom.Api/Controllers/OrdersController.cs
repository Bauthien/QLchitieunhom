using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Common;
using QLChiTieuNhom.Api.Data;
using QLChiTieuNhom.Api.Dtos;
using QLChiTieuNhom.Api.Models;
using QLChiTieuNhom.Api.Services;

namespace QLChiTieuNhom.Api.Controllers;

/// <summary>[MEMBER] Đặt hàng (checkout), xem / tìm kiếm đơn của mình, thanh toán online.</summary>
[ApiController]
[Route("api/orders")]
[Authorize]
public class OrdersController(AppDbContext db, PaymentQrService payment) : ControllerBase
{
    [HttpPost("checkout")]
    public async Task<IActionResult> Checkout(CheckoutRequest req)
    {
        if (!PaymentMethods.All.Contains(req.PaymentMethod)) return BadRequest(new { message = "Phương thức thanh toán không hợp lệ" });
        var uid = User.GetUserId();

        if (req.GroupId.HasValue && !await db.GroupMembers.AnyAsync(m => m.GroupId == req.GroupId && m.UserId == uid))
            return BadRequest(new { message = "Bạn không thuộc nhóm này" });

        var cart = await db.CartItems.Include(c => c.Product).Where(c => c.UserId == uid).ToListAsync();
        if (cart.Count == 0) return BadRequest(new { message = "Giỏ hàng đang trống" });

        var outOfStock = cart.FirstOrDefault(c => c.Quantity > c.Product!.Stock);
        if (outOfStock != null)
            return BadRequest(new { message = $"\"{outOfStock.Product!.Name}\" chỉ còn {outOfStock.Product.Stock} {outOfStock.Product.Unit}" });

        // Số điện thoại lấy theo hồ sơ (không đổi khi đặt hàng). Lần đầu chưa có thì lưu số vừa nhập vào hồ sơ.
        // Địa chỉ sửa được khi đặt hàng; nếu hồ sơ chưa có địa chỉ thì lưu luôn vào hồ sơ.
        var me = await db.Users.FindAsync(uid);
        var phone = string.IsNullOrWhiteSpace(me!.Phone) ? req.Phone.Trim() : me.Phone!;
        if (string.IsNullOrWhiteSpace(me.Phone)) me.Phone = phone;
        if (string.IsNullOrWhiteSpace(me.Address)) me.Address = req.Address.Trim();

        var order = new Order
        {
            Code = await NewCodeAsync(),
            UserId = uid,
            GroupId = req.GroupId,
            ReceiverName = req.ReceiverName.Trim(),
            Phone = phone,
            Address = req.Address.Trim(),
            Note = req.Note,
            PaymentMethod = req.PaymentMethod,
        };
        foreach (var c in cart)
        {
            order.Items.Add(new OrderItem
            {
                ProductId = c.ProductId, ProductName = c.Product!.Name, ProductImage = c.Product.ImageUrl,
                UnitPrice = c.Product.Price, Quantity = c.Quantity,
            });
            c.Product.Stock -= c.Quantity; // trừ tồn kho
        }
        order.TotalAmount = order.Items.Sum(i => i.UnitPrice * i.Quantity);

        db.Orders.Add(order);
        db.CartItems.RemoveRange(cart); // làm trống giỏ
        await db.SaveChangesAsync();
        return Ok(await LoadDto(order.Id));
    }

    /// <summary>Danh sách đơn của tôi + tìm kiếm theo mã đơn / tên sản phẩm (có phân trang).</summary>
    [HttpGet]
    public async Task<IActionResult> MyOrders(string? search, string? status, int page = 1, int pageSize = 10)
    {
        var uid = User.GetUserId();
        var q = db.Orders.Include(o => o.User).Include(o => o.Group).Include(o => o.Items).Where(o => o.UserId == uid);
        if (!string.IsNullOrWhiteSpace(status)) q = q.Where(o => o.Status == status);
        if (!string.IsNullOrWhiteSpace(search))
        {
            var s = search.Trim();
            q = q.Where(o => o.Code.Contains(s) || o.Items.Any(i => i.ProductName.Contains(s)));
        }
        var paged = await q.OrderByDescending(o => o.CreatedAt).AsSplitQuery().ToPagedAsync(page, pageSize);
        return Ok(new PagedResult<OrderDto>(paged.Items.Select(o => OrderDto.From(o)).ToList(), paged.Page, paged.PageSize, paged.TotalItems, paged.TotalPages));
    }

    [HttpGet("{id:int}")]
    public async Task<IActionResult> Detail(int id)
    {
        var dto = await LoadDto(id);
        if (dto == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        var uid = User.GetUserId();
        // Được xem: chủ đơn, admin, hoặc thành viên cùng nhóm (đơn tính vào chi tiêu nhóm)
        var allowed = dto.UserId == uid || User.IsInRole(Roles.Admin) ||
                      (dto.GroupId.HasValue && await db.GroupMembers.AnyAsync(m => m.GroupId == dto.GroupId && m.UserId == uid));
        if (!allowed) return StatusCode(403, new { message = "Bạn không có quyền xem đơn hàng này" });
        return Ok(dto);
    }

    [HttpPost("{id:int}/cancel")]
    public async Task<IActionResult> Cancel(int id)
    {
        var order = await db.Orders.Include(o => o.Items).FirstOrDefaultAsync(o => o.Id == id && o.UserId == User.GetUserId());
        if (order == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        if (order.Status != OrderStatus.Pending) return BadRequest(new { message = "Chỉ hủy được đơn đang chờ xác nhận" });
        if (order.IsPaid) return BadRequest(new { message = "Đơn đã thanh toán, vui lòng liên hệ admin để hủy" });
        await RestoreStockAsync(db, order);
        order.Status = OrderStatus.Cancelled;
        order.UpdatedAt = DateTime.Now;
        await db.SaveChangesAsync();
        return Ok(await LoadDto(id));
    }

    /// <summary>Lấy nội dung mã QR thanh toán (VietQR / VNPay) do server tự tạo.</summary>
    [HttpGet("{id:int}/payment")]
    public async Task<IActionResult> PaymentInfo(int id)
    {
        var order = await db.Orders.FirstOrDefaultAsync(o => o.Id == id && o.UserId == User.GetUserId());
        if (order == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        if (order.PaymentMethod == PaymentMethods.Cod) return BadRequest(new { message = "Đơn hàng thanh toán khi nhận hàng" });
        return Ok(payment.BuildPaymentInfo(order));
    }

    /// <summary>Nút "Giả lập thanh toán thành công" (dùng khi demo, thay cho callback của ngân hàng/VNPay).</summary>
    [HttpPost("{id:int}/simulate-payment")]
    public async Task<IActionResult> SimulatePayment(int id)
    {
        var order = await db.Orders.FirstOrDefaultAsync(o => o.Id == id && o.UserId == User.GetUserId());
        if (order == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        if (order.Status == OrderStatus.Cancelled) return BadRequest(new { message = "Đơn hàng đã bị hủy" });
        if (!order.IsPaid)
        {
            order.IsPaid = true;
            order.PaidAt = DateTime.Now;
            order.UpdatedAt = DateTime.Now;
            await db.SaveChangesAsync();
        }
        return Ok(await LoadDto(id));
    }

    private async Task<OrderDto?> LoadDto(int id)
    {
        var o = await db.Orders.Include(x => x.User).Include(x => x.Group).Include(x => x.Items)
            .AsSplitQuery().FirstOrDefaultAsync(x => x.Id == id);
        return o == null ? null : OrderDto.From(o);
    }

    private async Task<string> NewCodeAsync()
    {
        while (true)
        {
            var code = $"DH{DateTime.Now:yyMMdd}{Random.Shared.Next(1000, 9999)}";
            if (!await db.Orders.AnyAsync(o => o.Code == code)) return code;
        }
    }

    /// <summary>Hoàn lại tồn kho khi đơn bị hủy.</summary>
    internal static async Task RestoreStockAsync(AppDbContext db, Order order)
    {
        foreach (var item in order.Items)
        {
            var p = await db.Products.FindAsync(item.ProductId);
            if (p != null) p.Stock += item.Quantity;
        }
    }
}
