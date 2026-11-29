using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Data;

/// <summary>
/// Tạo database (nếu chưa có) và thêm dữ liệu mẫu để chạy là đăng nhập được ngay.
/// Tài khoản mẫu:
///   Admin : admin@qlchitieu.com  / Admin@123
///   Member: member@qlchitieu.com / Member@123
///   Member: lan@qlchitieu.com    / Member@123
/// </summary>
public static class DbSeeder
{
    public static async Task SeedAsync(AppDbContext db)
    {
        await db.Database.EnsureCreatedAsync();
        await SchemaUpgrade.RunAsync(db); // thêm cột / bảng mới cho database tạo từ bản cũ
        if (await db.Users.AnyAsync())
        {
            await SchemaUpgrade.BackfillAsync(db);
            return;
        }

        var admin = NewUser("Quản trị viên", "admin@qlchitieu.com", "Admin@123", Roles.Admin, "0900000001");
        var tan = NewUser("Nguyễn Thiện Tân", "member@qlchitieu.com", "Member@123", Roles.Member, "0900000002");
        var lan = NewUser("Trần Thị Lan", "lan@qlchitieu.com", "Member@123", Roles.Member, "0900000003");
        var minh = NewUser("Lê Văn Minh", "minh@qlchitieu.com", "Member@123", Roles.Member, "0900000004");
        db.Users.AddRange(admin, tan, lan, minh);

        var cats = new Dictionary<string, Category>
        {
            ["food"] = new() { Name = "Thực phẩm", Description = "Gạo, mì, đồ khô, thực phẩm tươi cho cả nhóm" },
            ["drink"] = new() { Name = "Đồ uống", Description = "Nước suối, cà phê, trà, nước ngọt" },
            ["home"] = new() { Name = "Đồ dùng sinh hoạt", Description = "Giấy vệ sinh, nước giặt, đồ dùng phòng trọ" },
            ["study"] = new() { Name = "Văn phòng phẩm", Description = "Vở, bút, giấy in, dụng cụ học tập" },
            ["tech"] = new() { Name = "Thiết bị điện tử", Description = "Ổ cắm, đèn, phụ kiện máy tính" },
            ["service"] = new() { Name = "Dịch vụ & Vé", Description = "Vé xe, vé xem phim, dịch vụ chung của nhóm" },
        };
        db.Categories.AddRange(cats.Values);

        var products = new List<Product>
        {
            P("food", "Gạo ST25 túi 5kg", 185000, 40, "túi", "Gạo thơm ST25 hạt dài, dẻo, phù hợp nấu cơm cho cả phòng."),
            P("food", "Mì Hảo Hảo thùng 30 gói", 115000, 60, "thùng", "Mì tôm chua cay, món ăn khuya quen thuộc của sinh viên."),
            P("food", "Trứng gà vỉ 30 quả", 75000, 35, "vỉ", "Trứng gà tươi, đóng vỉ 30 quả."),
            P("food", "Dầu ăn Simply 2 lít", 98000, 25, "chai", "Dầu đậu nành nguyên chất."),
            P("food", "Nước mắm Nam Ngư 750ml", 42000, 50, "chai", "Nước mắm cá cơm đậm đà."),
            P("food", "Thịt heo xay 500g", 65000, 20, "khay", "Thịt heo xay tươi, đóng khay."),
            P("drink", "Nước suối Aquafina thùng 24 chai", 110000, 45, "thùng", "Nước tinh khiết chai 500ml."),
            P("drink", "Cà phê sữa G7 hộp 18 gói", 62000, 70, "hộp", "Cà phê hòa tan 3 trong 1."),
            P("drink", "Trà xanh Không Độ lốc 6 chai", 54000, 40, "lốc", "Trà xanh giải nhiệt."),
            P("drink", "Sữa tươi Vinamilk thùng 48 hộp", 365000, 15, "thùng", "Sữa tươi tiệt trùng có đường 180ml."),
            P("drink", "Bình nước lọc 20 lít", 60000, 30, "bình", "Nước uống đóng bình, giao tận phòng."),
            P("home", "Giấy vệ sinh Bless You 10 cuộn", 79000, 50, "lốc", "Giấy 3 lớp mềm mại."),
            P("home", "Nước giặt OMO 3.6kg", 189000, 25, "túi", "Nước giặt sạch nhanh, thơm lâu."),
            P("home", "Nước rửa chén Sunlight 750g", 32000, 60, "chai", "Hương chanh, sạch bóng dầu mỡ."),
            P("home", "Túi rác cuộn 3 cuộn", 28000, 80, "bịch", "Túi đựng rác tự hủy sinh học."),
            P("home", "Chổi + ki hốt rác", 69000, 20, "bộ", "Bộ chổi nhựa kèm ki hốt rác."),
            P("study", "Vở kẻ ngang 200 trang (lốc 10)", 120000, 40, "lốc", "Vở giấy trắng chống lóa."),
            P("study", "Bút bi Thiên Long hộp 20 cây", 65000, 55, "hộp", "Bút bi mực xanh trơn êm."),
            P("study", "Giấy in A4 Double A 500 tờ", 89000, 30, "ram", "Giấy in 70gsm, in hai mặt tốt."),
            P("study", "Bìa hồ sơ nút bấm (10 cái)", 35000, 45, "xấp", "Bìa nhựa đựng tài liệu."),
            P("tech", "Ổ cắm điện Điện Quang 6 lỗ", 145000, 20, "cái", "Ổ cắm có công tắc và chống quá tải."),
            P("tech", "Đèn bàn LED chống cận", 239000, 15, "cái", "Ánh sáng 3 chế độ, bảo vệ mắt."),
            P("tech", "Cáp sạc Type-C 1m", 59000, 60, "sợi", "Hỗ trợ sạc nhanh 3A."),
            P("tech", "Chuột không dây Logitech M190", 249000, 18, "cái", "Chuột không dây pin bền."),
            P("tech", "Router Wi-Fi TP-Link Archer C6", 590000, 8, "cái", "Wi-Fi 2 băng tần cho cả phòng."),
            P("service", "Vé xem phim 2D (combo 4 vé)", 320000, 25, "combo", "Áp dụng các ngày trong tuần."),
            P("service", "Vé xe khách TP.HCM - Đà Lạt", 280000, 30, "vé", "Xe giường nằm, khởi hành buổi tối."),
            P("service", "Gói Internet phòng trọ 1 tháng", 220000, 50, "gói", "Cáp quang 150Mbps dùng chung."),
            P("service", "Dịch vụ dọn phòng 1 lần", 150000, 40, "lần", "Dọn dẹp, lau sàn phòng trọ."),
            P("service", "Thuê sân bóng mini 1 giờ", 300000, 20, "giờ", "Sân cỏ nhân tạo 5 người."),
        };
        // Giãn thời gian tạo để "sản phẩm mới nhất" có thứ tự rõ ràng
        for (var i = 0; i < products.Count; i++) products[i].CreatedAt = DateTime.Now.AddHours(-(products.Count - i) * 3);
        db.Products.AddRange(products);
        await db.SaveChangesAsync();

        // Nhóm mẫu
        var group = new Group
        {
            Name = "Phòng 302 - KTX khu B",
            Description = "Mua chung đồ dùng và chia tiền chi tiêu phòng",
            InviteCode = "PHONG302",
            MonthlyBudget = 3000000,
            OwnerId = tan.Id,
        };
        // Cả phòng vào nhóm từ đầu tháng trước (trước các đơn mẫu) để chia tiền đơn cũ cho đủ 3 người
        var joined = DateTime.Today.AddMonths(-1);
        group.Members.Add(new GroupMember { UserId = tan.Id, JoinedAt = joined });
        group.Members.Add(new GroupMember { UserId = lan.Id, JoinedAt = joined });
        group.Members.Add(new GroupMember { UserId = minh.Id, JoinedAt = joined });
        db.Groups.Add(group);
        await db.SaveChangesAsync();

        // Một vài đơn hàng mẫu để có số liệu thống kê
        var rnd = new Random(7);
        var buyers = new[] { tan, lan, minh, tan, lan };
        var statuses = new[] { OrderStatus.Completed, OrderStatus.Completed, OrderStatus.Shipping, OrderStatus.Confirmed, OrderStatus.Pending };
        var methods = new[] { PaymentMethods.VietQr, PaymentMethods.Cod, PaymentMethods.VnPay, PaymentMethods.Cod, PaymentMethods.VietQr };
        for (var i = 0; i < buyers.Length; i++)
        {
            var u = buyers[i];
            var created = DateTime.Now.AddDays(-(buyers.Length - i) * 2).AddHours(-rnd.Next(1, 10));
            var order = new Order
            {
                Code = $"DH{created:yyMMdd}{1000 + i}",
                UserId = u.Id,
                GroupId = i == 4 ? null : group.Id,
                ReceiverName = u.FullName,
                Phone = u.Phone ?? "",
                Address = "Phòng 302, KTX khu B, ĐHQG TP.HCM",
                Status = statuses[i],
                PaymentMethod = methods[i],
                CreatedAt = created,
            };
            foreach (var p in products.OrderBy(_ => rnd.Next()).Take(rnd.Next(1, 4)))
            {
                var qty = rnd.Next(1, 3);
                order.Items.Add(new OrderItem { ProductId = p.Id, ProductName = p.Name, ProductImage = p.ImageUrl, UnitPrice = p.Price, Quantity = qty });
                order.TotalAmount += p.Price * qty;
            }
            if (order.Status == OrderStatus.Completed || order.PaymentMethod != PaymentMethods.Cod && order.Status != OrderStatus.Pending)
            {
                order.IsPaid = true;
                order.PaidAt = created.AddMinutes(5);
            }
            if (order.Status == OrderStatus.Completed) order.CompletedAt = created.AddDays(1); // để doanh thu có ngày hoàn thành
            db.Orders.Add(order);
            if (order.GroupId != null)
                db.GroupActivities.Add(new GroupActivity { GroupId = group.Id, UserId = u.Id, Action = $"đã đặt đơn {order.Code}", CreatedAt = created });
        }
        // Ba bạn cùng phòng đã là bạn bè (để thử "Thêm bạn vào nhóm", tìm bạn...) và nhật ký nhóm có sẵn vài dòng
        foreach (var (a, b) in new[] { (tan, lan), (tan, minh), (lan, minh) })
            db.Friendships.Add(new Friendship { RequesterId = a.Id, AddresseeId = b.Id, Status = FriendStatus.Accepted, CreatedAt = joined, RespondedAt = joined });
        db.GroupActivities.Add(new GroupActivity { GroupId = group.Id, UserId = tan.Id, Action = "đã tạo nhóm", CreatedAt = joined });
        db.GroupActivities.Add(new GroupActivity { GroupId = group.Id, UserId = lan.Id, Action = "đã tham gia nhóm bằng mã mời", CreatedAt = joined.AddMinutes(5) });
        db.GroupActivities.Add(new GroupActivity { GroupId = group.Id, UserId = minh.Id, Action = "đã tham gia nhóm bằng mã mời", CreatedAt = joined.AddMinutes(9) });
        await db.SaveChangesAsync();
        await SchemaUpgrade.BackfillAsync(db); // lịch sử tham gia nhóm cho dữ liệu mẫu

        Product P(string cat, string name, decimal price, int stock, string unit, string desc) =>
            new() { Category = cats[cat], Name = name, Price = price, Stock = stock, Unit = unit, Description = desc };
    }

    private static User NewUser(string name, string email, string password, string role, string phone) => new()
    {
        FullName = name,
        Email = email,
        PasswordHash = BCrypt.Net.BCrypt.HashPassword(password),
        Role = role,
        Phone = phone,
        IsEmailVerified = true,
    };
}
