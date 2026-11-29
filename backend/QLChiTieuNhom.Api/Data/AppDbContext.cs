using Microsoft.EntityFrameworkCore;
using QLChiTieuNhom.Api.Models;

namespace QLChiTieuNhom.Api.Data;

public class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options)
{
    public DbSet<User> Users => Set<User>();
    public DbSet<Category> Categories => Set<Category>();
    public DbSet<Product> Products => Set<Product>();
    public DbSet<CartItem> CartItems => Set<CartItem>();
    public DbSet<Group> Groups => Set<Group>();
    public DbSet<GroupMember> GroupMembers => Set<GroupMember>();
    public DbSet<Order> Orders => Set<Order>();
    public DbSet<OrderItem> OrderItems => Set<OrderItem>();
    public DbSet<GroupFundTransaction> GroupFundTransactions => Set<GroupFundTransaction>();
    public DbSet<Friendship> Friendships => Set<Friendship>();
    public DbSet<GroupExpense> GroupExpenses => Set<GroupExpense>();
    public DbSet<GroupExpenseShare> GroupExpenseShares => Set<GroupExpenseShare>();
    public DbSet<Settlement> Settlements => Set<Settlement>();
    public DbSet<GroupCategoryBudget> GroupCategoryBudgets => Set<GroupCategoryBudget>();
    public DbSet<GroupBudgetAlert> GroupBudgetAlerts => Set<GroupBudgetAlert>();
    public DbSet<GroupActivity> GroupActivities => Set<GroupActivity>();
    public DbSet<Notification> Notifications => Set<Notification>();
    public DbSet<GroupMemberPeriod> GroupMemberPeriods => Set<GroupMemberPeriod>();

    protected override void OnModelCreating(ModelBuilder b)
    {
        // Collation không phân biệt hoa thường và dấu (vẫn lưu tiếng Việt Unicode):
        // tìm "ca phe" vẫn ra "Cà phê".
        b.UseCollation("Latin1_General_100_CI_AI");

        b.Entity<User>(e =>
        {
            e.HasIndex(x => x.Email).IsUnique();
            e.Property(x => x.FullName).HasMaxLength(100).IsRequired();
            e.Property(x => x.Email).HasMaxLength(150).IsRequired();
            e.Property(x => x.Phone).HasMaxLength(20);
            e.Property(x => x.Address).HasMaxLength(300);
            e.Property(x => x.Role).HasMaxLength(20);
            e.Property(x => x.Provider).HasMaxLength(20);
            e.Property(x => x.OtpCode).HasMaxLength(10);
            e.Property(x => x.OtpPurpose).HasMaxLength(20);
            e.Property(x => x.PendingEmail).HasMaxLength(150);
            e.Property(x => x.PersonalMonthlyBudget).HasPrecision(18, 0);
            e.Property(x => x.PersonalBudgetAlert).HasMaxLength(30);
        });

        b.Entity<Category>(e =>
        {
            e.HasIndex(x => x.Name).IsUnique();
            e.Property(x => x.Name).HasMaxLength(100).IsRequired();
            e.Property(x => x.Description).HasMaxLength(500);
        });

        b.Entity<Product>(e =>
        {
            e.Property(x => x.Name).HasMaxLength(200).IsRequired();
            e.Property(x => x.Unit).HasMaxLength(30);
            e.Property(x => x.Price).HasPrecision(18, 0);
            // Không cho xóa danh mục khi còn sản phẩm (kiểm tra ở API + khóa ngoại)
            e.HasOne(x => x.Category).WithMany(c => c.Products)
             .HasForeignKey(x => x.CategoryId).OnDelete(DeleteBehavior.Restrict);
        });

        b.Entity<CartItem>(e =>
        {
            e.HasIndex(x => new { x.UserId, x.ProductId }).IsUnique();
            e.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
            e.HasOne(x => x.Product).WithMany().HasForeignKey(x => x.ProductId).OnDelete(DeleteBehavior.Cascade);
        });

        b.Entity<Group>(e =>
        {
            e.HasIndex(x => x.InviteCode).IsUnique();
            e.Property(x => x.Name).HasMaxLength(100).IsRequired();
            e.Property(x => x.InviteCode).HasMaxLength(10);
            e.Property(x => x.MonthlyBudget).HasPrecision(18, 0);
            e.Property(x => x.FundBalance).HasPrecision(18, 0);
            e.Property(x => x.WeeklyBudget).HasPrecision(18, 0);
            e.HasOne(x => x.Owner).WithMany().HasForeignKey(x => x.OwnerId).OnDelete(DeleteBehavior.Restrict);
        });

        b.Entity<GroupMember>(e =>
        {
            e.HasKey(x => new { x.GroupId, x.UserId });
            e.HasOne(x => x.Group).WithMany(g => g.Members).HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.Cascade);
            e.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
        });

        b.Entity<Order>(e =>
        {
            e.HasIndex(x => x.Code).IsUnique();
            e.Property(x => x.Code).HasMaxLength(20);
            e.Property(x => x.ReceiverName).HasMaxLength(100);
            e.Property(x => x.Phone).HasMaxLength(20);
            e.Property(x => x.Address).HasMaxLength(300);
            e.Property(x => x.Note).HasMaxLength(500);
            e.Property(x => x.Status).HasMaxLength(20);
            e.Property(x => x.PaymentMethod).HasMaxLength(20);
            e.Property(x => x.TotalAmount).HasPrecision(18, 0);
            e.Property(x => x.CancelReason).HasMaxLength(500);
            e.Property(x => x.CancelledBy).HasMaxLength(20);
            e.Property(x => x.ReturnStatus).HasMaxLength(20);
            e.Property(x => x.ReturnReason).HasMaxLength(500);
            e.Property(x => x.ReturnImages).HasMaxLength(1000);
            e.Property(x => x.ReturnNote).HasMaxLength(500);
            e.Property(x => x.RefundStatus).HasMaxLength(20);
            e.Property(x => x.RefundAmount).HasPrecision(18, 0);
            e.HasOne(x => x.User).WithMany(u => u.Orders).HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Restrict);
            // Xóa nhóm thì đơn hàng vẫn giữ, chỉ bỏ liên kết nhóm
            e.HasOne(x => x.Group).WithMany(g => g.Orders).HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.SetNull);
        });

        b.Entity<GroupFundTransaction>(e =>
        {
            e.HasIndex(x => x.Code).IsUnique();
            e.Property(x => x.Code).HasMaxLength(20);
            e.Property(x => x.Type).HasMaxLength(20);
            e.Property(x => x.Status).HasMaxLength(20);
            e.Property(x => x.Note).HasMaxLength(300);
            e.Property(x => x.Amount).HasPrecision(18, 0);
            e.HasOne(x => x.Group).WithMany().HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.Cascade);
            e.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Restrict);
        });

        b.Entity<Friendship>(e =>
        {
            e.HasIndex(x => new { x.RequesterId, x.AddresseeId }).IsUnique();
            e.Property(x => x.Status).HasMaxLength(20);
            e.HasOne(x => x.Requester).WithMany().HasForeignKey(x => x.RequesterId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne(x => x.Addressee).WithMany().HasForeignKey(x => x.AddresseeId).OnDelete(DeleteBehavior.Restrict);
        });

        b.Entity<GroupExpense>(e =>
        {
            e.Property(x => x.Type).HasMaxLength(20);
            e.Property(x => x.Title).HasMaxLength(200);
            e.Property(x => x.Category).HasMaxLength(100);
            e.Property(x => x.SplitMode).HasMaxLength(20);
            e.Property(x => x.Note).HasMaxLength(500);
            e.Property(x => x.Amount).HasPrecision(18, 0);
            e.HasIndex(x => new { x.GroupId, x.Date });
            e.HasOne(x => x.Group).WithMany().HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.Cascade);
            e.HasOne(x => x.PaidBy).WithMany().HasForeignKey(x => x.PaidById).OnDelete(DeleteBehavior.Restrict);
        });

        b.Entity<GroupExpenseShare>(e =>
        {
            e.Property(x => x.Value).HasPrecision(18, 2);
            e.Property(x => x.Amount).HasPrecision(18, 0);
            e.HasOne(x => x.Expense).WithMany(x => x.Shares).HasForeignKey(x => x.ExpenseId).OnDelete(DeleteBehavior.Cascade);
            e.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Restrict);
        });

        b.Entity<Settlement>(e =>
        {
            e.Property(x => x.Amount).HasPrecision(18, 0);
            e.Property(x => x.Status).HasMaxLength(20);
            e.Property(x => x.Note).HasMaxLength(300);
            e.HasOne(x => x.Group).WithMany().HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.Cascade);
            e.HasOne(x => x.FromUser).WithMany().HasForeignKey(x => x.FromUserId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne(x => x.ToUser).WithMany().HasForeignKey(x => x.ToUserId).OnDelete(DeleteBehavior.Restrict);
        });

        b.Entity<GroupCategoryBudget>(e =>
        {
            e.HasIndex(x => new { x.GroupId, x.Category }).IsUnique();
            e.Property(x => x.Category).HasMaxLength(100);
            e.Property(x => x.MonthlyLimit).HasPrecision(18, 0);
            e.HasOne(x => x.Group).WithMany().HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.Cascade);
        });

        b.Entity<GroupBudgetAlert>(e =>
        {
            e.HasIndex(x => new { x.GroupId, x.Key }).IsUnique();
            e.Property(x => x.Key).HasMaxLength(150);
            e.HasOne<Group>().WithMany().HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.Cascade);
        });

        b.Entity<GroupActivity>(e =>
        {
            e.Property(x => x.Action).HasMaxLength(500);
            e.HasIndex(x => new { x.GroupId, x.CreatedAt });
            e.HasOne(x => x.Group).WithMany().HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.Cascade);
            e.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.SetNull);
        });

        b.Entity<GroupMemberPeriod>(e =>
        {
            e.HasIndex(x => new { x.GroupId, x.UserId });
            e.HasOne(x => x.Group).WithMany().HasForeignKey(x => x.GroupId).OnDelete(DeleteBehavior.Cascade);
            e.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Restrict);
        });

        b.Entity<Notification>(e =>
        {
            e.Property(x => x.Type).HasMaxLength(20);
            e.Property(x => x.Title).HasMaxLength(200);
            e.Property(x => x.Body).HasMaxLength(500);
            e.Property(x => x.Link).HasMaxLength(100);
            e.HasIndex(x => new { x.UserId, x.IsRead, x.CreatedAt });
            e.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
        });

        b.Entity<OrderItem>(e =>
        {
            e.Property(x => x.ProductName).HasMaxLength(200);
            e.Property(x => x.UnitPrice).HasPrecision(18, 0);
            e.HasOne(x => x.Order).WithMany(o => o.Items).HasForeignKey(x => x.OrderId).OnDelete(DeleteBehavior.Cascade);
            // Không cho xóa sản phẩm đã nằm trong đơn hàng
            e.HasOne(x => x.Product).WithMany().HasForeignKey(x => x.ProductId).OnDelete(DeleteBehavior.Restrict);
        });
    }
}
