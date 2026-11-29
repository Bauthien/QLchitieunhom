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
public class OrdersController(AppDbContext db, PaymentQrService payment, FileStorageService files, RealtimeNotifier realtime,
    GroupMoney money) : ControllerBase
{
    [HttpPost("checkout")]
    public async Task<IActionResult> Checkout(CheckoutRequest req)
    {
        if (!PaymentMethods.All.Contains(req.PaymentMethod)) return BadRequest(new { message = "Phương thức thanh toán không hợp lệ" });
        var uid = User.GetUserId();

        if (req.PaymentMethod == PaymentMethods.Fund && !req.GroupId.HasValue)
            return BadRequest(new { message = "Hãy chọn nhóm để thanh toán bằng quỹ nhóm" });
        if (req.GroupId.HasValue && !await db.GroupMembers.AnyAsync(m => m.GroupId == req.GroupId && m.UserId == uid))
            return BadRequest(new { message = "Bạn không thuộc nhóm này" });
        if (req.GroupId.HasValue)
        {
            var end = await db.Groups.Where(g => g.Id == req.GroupId).Select(g => g.EndDate).FirstOrDefaultAsync();
            if (end.HasValue && DateTime.Today > end.Value.Date)
                return BadRequest(new { message = $"Nhóm đã kết thúc ngày {end.Value:dd/MM/yyyy}, không tính thêm đơn vào nhóm được. Hãy chọn nhóm khác hoặc chi tiêu cá nhân" });
        }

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
        }
        order.TotalAmount = order.Items.Sum(i => i.UnitPrice * i.Quantity);

        // Mọi thay đổi (trừ quỹ, tạo đơn, trừ kho, xóa giỏ) cùng thành công hoặc cùng hủy
        await using var tx = await db.Database.BeginTransactionAsync();
        if (req.PaymentMethod == PaymentMethods.Fund)
        {
            // Trừ quỹ chỉ khi đủ tiền (kiểm tra và trừ trong cùng một câu lệnh, hai người đặt cùng lúc cũng không âm quỹ)
            var total = order.TotalAmount;
            var updated = await db.Groups.Where(g => g.Id == req.GroupId && g.FundBalance >= total)
                .ExecuteUpdateAsync(x => x.SetProperty(g => g.FundBalance, g => g.FundBalance - total));
            if (updated == 0)
            {
                var balance = await db.Groups.Where(g => g.Id == req.GroupId).Select(g => g.FundBalance).FirstAsync();
                return BadRequest(new { message = $"Quỹ nhóm không đủ: còn {OrderMoney.Money(balance)}, đơn cần {OrderMoney.Money(total)}. Hãy nạp thêm quỹ hoặc chọn cách thanh toán khác" });
            }
            order.IsPaid = true;
            order.PaidAt = DateTime.Now;
        }

        // Trừ tồn kho bằng câu lệnh có điều kiện "còn đủ hàng": hai người cùng đặt món cuối cùng
        // thì chỉ một người thành công, kho không bao giờ âm
        foreach (var c in cart)
        {
            var qty = c.Quantity;
            var ok = await db.Products.Where(p => p.Id == c.ProductId && p.Stock >= qty)
                .ExecuteUpdateAsync(x => x.SetProperty(p => p.Stock, p => p.Stock - qty));
            if (ok == 0)
                return BadRequest(new { message = $"\"{c.Product!.Name}\" vừa hết hàng hoặc không còn đủ số lượng, vui lòng kiểm tra lại giỏ" });
        }

        db.Orders.Add(order);
        db.CartItems.RemoveRange(cart); // làm trống giỏ
        await db.SaveChangesAsync();
        if (req.GroupId.HasValue)
            GroupLog.Add(db, req.GroupId.Value, uid, $"đã đặt đơn {order.Code} {OrderMoney.Money(order.TotalAmount)}"
                + (req.PaymentMethod == PaymentMethods.Fund ? " (trả bằng quỹ nhóm)" : ""));
        if (req.PaymentMethod == PaymentMethods.Fund)
        {
            db.GroupFundTransactions.Add(new GroupFundTransaction
            {
                Code = await OrderMoney.NewFundCodeAsync(db, "TT"),
                GroupId = req.GroupId!.Value, UserId = uid, Type = FundTxType.Payment, Amount = order.TotalAmount,
                Status = "Completed", OrderId = order.Id, Note = $"Thanh toán đơn {order.Code}", CompletedAt = DateTime.Now,
            });
            await db.SaveChangesAsync();
        }
        await db.SaveChangesAsync();
        await tx.CommitAsync();
        await realtime.OrderChanged(order, "created");
        if (req.GroupId.HasValue) await money.CheckBudgetsAsync(req.GroupId.Value);
        // Ngân sách cá nhân: đơn riêng tính cho người mua, đơn nhóm tính phần của từng thành viên
        var affected = req.GroupId.HasValue
            ? await db.GroupMembers.Where(m => m.GroupId == req.GroupId).Select(m => m.UserId).ToListAsync()
            : [uid];
        foreach (var u in affected) await money.CheckPersonalBudgetAsync(u);
        return Ok(await LoadDto(order.Id));
    }

    /// <summary>Danh sách đơn của tôi + tìm kiếm theo mã đơn / tên sản phẩm (có phân trang).</summary>
    [HttpGet]
    public async Task<IActionResult> MyOrders(string? search, string? status, int page = 1, int pageSize = 10)
    {
        var uid = User.GetUserId();
        var q = db.Orders.Include(o => o.User).Include(o => o.Group).Include(o => o.Items).Where(o => o.UserId == uid);
        // Ngoài trạng thái đơn còn lọc được: ReturnRequested (đang chờ duyệt trả), ReturnRejected (trả hàng thất bại), RefundPending
        if (status == "ReturnRequested") q = q.Where(o => o.ReturnStatus == ReturnStatus.Requested);
        else if (status == "ReturnRejected") q = q.Where(o => o.ReturnStatus == ReturnStatus.Rejected);
        else if (status == "RefundPending") q = q.Where(o => o.RefundStatus == RefundStatus.Pending);
        else if (!string.IsNullOrWhiteSpace(status)) q = q.Where(o => o.Status == status);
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

    /// <summary>
    /// Khách hủy đơn: được hủy khi đơn đang chờ xác nhận hoặc đã xác nhận (chưa giao), phải có lý do.
    /// Đơn đang giao thì không hủy được. Đơn đã thanh toán thì được hoàn tiền (quỹ nhóm: hoàn ngay).
    /// </summary>
    [HttpPost("{id:int}/cancel")]
    public async Task<IActionResult> Cancel(int id, [FromBody(EmptyBodyBehavior = Microsoft.AspNetCore.Mvc.ModelBinding.EmptyBodyBehavior.Allow)] CancelOrderRequest? req)
    {
        var order = await db.Orders.Include(o => o.Items).FirstOrDefaultAsync(o => o.Id == id && o.UserId == User.GetUserId());
        if (order == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        if (order.Status == OrderStatus.Shipping)
            return BadRequest(new { message = "Đơn hàng đang được giao, không thể hủy. Sau khi nhận hàng bạn có thể yêu cầu trả hàng" });
        if (order.Status != OrderStatus.Pending && order.Status != OrderStatus.Confirmed)
            return BadRequest(new { message = "Đơn hàng không thể hủy ở trạng thái này" });
        if (string.IsNullOrWhiteSpace(req?.Reason)) return BadRequest(new { message = "Vui lòng chọn hoặc nhập lý do hủy đơn" });

        await using var tx = await db.Database.BeginTransactionAsync();
        // Chuyển sang "Đã hủy" chỉ khi trạng thái chưa đổi: bấm hủy nhiều lần thì chỉ một lần hoàn kho, hoàn quỹ
        if (!await OrderMoney.ClaimStatusAsync(db, order.Id, order.Status, OrderStatus.Cancelled))
            return BadRequest(new { message = "Đơn hàng vừa được xử lý, vui lòng tải lại" });
        await RestoreStockAsync(db, order);
        await OrderMoney.RefundIfPaidAsync(db, order);
        order.Status = OrderStatus.Cancelled;
        order.CancelReason = req.Reason.Trim();
        order.CancelledBy = "Customer";
        order.UpdatedAt = DateTime.Now;
        if (order.GroupId.HasValue) GroupLog.Add(db, order.GroupId.Value, order.UserId, $"đã hủy đơn {order.Code} ({order.CancelReason})");
        await db.SaveChangesAsync();
        await tx.CommitAsync();
        await realtime.OrderChanged(order, "cancelled");
        return Ok(await LoadDto(id));
    }

    /// <summary>
    /// Yêu cầu trả hàng: đơn đã hoàn thành, trong vòng 7 ngày, kèm lý do và 1-3 ảnh minh chứng.
    /// Admin duyệt thì đơn chuyển "Đã trả hàng" và được hoàn tiền.
    /// </summary>
    [HttpPost("{id:int}/return")]
    [RequestSizeLimit(20 * 1024 * 1024)]
    public async Task<IActionResult> RequestReturn(int id, [FromForm] string? reason, [FromForm] List<IFormFile>? images)
    {
        var order = await db.Orders.FirstOrDefaultAsync(o => o.Id == id && o.UserId == User.GetUserId());
        if (order == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        if (order.Status != OrderStatus.Completed) return BadRequest(new { message = "Chỉ yêu cầu trả hàng với đơn đã nhận hàng (hoàn thành)" });
        if (order.ReturnStatus != null) return BadRequest(new { message = "Đơn hàng này đã gửi yêu cầu trả hàng" });
        var completedAt = order.CompletedAt ?? order.UpdatedAt ?? order.CreatedAt;
        if (DateTime.Now > completedAt.AddDays(OrderDto.ReturnDays))
            return BadRequest(new { message = $"Đã quá {OrderDto.ReturnDays} ngày kể từ khi nhận hàng, không thể yêu cầu trả hàng" });
        if (string.IsNullOrWhiteSpace(reason)) return BadRequest(new { message = "Vui lòng nhập lý do trả hàng" });
        images ??= [];
        if (images.Count == 0) return BadRequest(new { message = "Vui lòng thêm ít nhất 1 ảnh sản phẩm" });
        if (images.Count > 3) return BadRequest(new { message = "Tối đa 3 ảnh" });

        var saved = new List<string>();
        try
        {
            foreach (var img in images) saved.Add(await files.SaveImageAsync(img, "returns"));
        }
        catch
        {
            foreach (var u in saved) files.Delete(u); // một ảnh lỗi thì bỏ hết ảnh đã lưu
            throw;
        }
        order.ReturnStatus = ReturnStatus.Requested;
        order.ReturnReason = reason.Trim();
        order.ReturnImages = string.Join(';', saved);
        order.ReturnRequestedAt = DateTime.Now;
        order.UpdatedAt = DateTime.Now;
        await db.SaveChangesAsync();
        await realtime.OrderChanged(order, "return-requested");
        return Ok(await LoadDto(id));
    }

    /// <summary>Lấy nội dung mã QR thanh toán (VietQR / VNPay) do server tự tạo.</summary>
    [HttpGet("{id:int}/payment")]
    public async Task<IActionResult> PaymentInfo(int id)
    {
        var order = await db.Orders.FirstOrDefaultAsync(o => o.Id == id && o.UserId == User.GetUserId());
        if (order == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        if (order.PaymentMethod == PaymentMethods.Cod) return BadRequest(new { message = "Đơn hàng thanh toán khi nhận hàng" });
        if (order.PaymentMethod == PaymentMethods.Fund) return BadRequest(new { message = "Đơn hàng đã trả bằng quỹ nhóm" });
        return Ok(payment.BuildPaymentInfo(order));
    }

    /// <summary>Nút "Giả lập thanh toán thành công" (dùng khi demo, thay cho callback của ngân hàng/VNPay).</summary>
    [HttpPost("{id:int}/simulate-payment")]
    public async Task<IActionResult> SimulatePayment(int id)
    {
        var order = await db.Orders.FirstOrDefaultAsync(o => o.Id == id && o.UserId == User.GetUserId());
        if (order == null) return NotFound(new { message = "Không tìm thấy đơn hàng" });
        if (order.PaymentMethod is not (PaymentMethods.VietQr or PaymentMethods.VnPay))
            return BadRequest(new { message = "Chỉ đơn chuyển khoản mới thanh toán online" });
        if (order.Status != OrderStatus.Pending) return BadRequest(new { message = "Đơn hàng không còn chờ thanh toán" });
        if (!order.IsPaid)
        {
            order.IsPaid = true;
            order.PaidAt = DateTime.Now;
            order.UpdatedAt = DateTime.Now;
            await db.SaveChangesAsync();
            await realtime.OrderChanged(order, "paid");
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

    /// <summary>Hoàn lại tồn kho khi đơn bị hủy / trả hàng (cộng thẳng trong câu lệnh, không mất số khi có người đặt cùng lúc).</summary>
    internal static async Task RestoreStockAsync(AppDbContext db, Order order)
    {
        foreach (var item in order.Items)
        {
            var qty = item.Quantity;
            await db.Products.Where(p => p.Id == item.ProductId)
                .ExecuteUpdateAsync(x => x.SetProperty(p => p.Stock, p => p.Stock + qty));
        }
    }
}
