namespace QLChiTieuNhom.Api.Models;

public static class ExpenseType
{
    public const string Expense = "Expense"; // một người trả tiền hộ cả nhóm
    public const string Income = "Income";   // một người nhận tiền thay cả nhóm (VD: bán ve chai, tiền cọc trả lại)
}

/// <summary>Cách chia tiền một khoản chi.</summary>
public static class SplitMode
{
    public const string Equal = "Equal";     // chia đều cho những người được chọn
    public const string Exact = "Exact";     // nhập số tiền từng người
    public const string Percent = "Percent"; // nhập phần trăm từng người (tổng 100%)
    public const string Shares = "Shares";   // theo phần (VD: A 2 phần, B 1 phần)
    public static readonly string[] All = [Equal, Exact, Percent, Shares];
}

/// <summary>Bảng GroupExpenses: khoản thu / chi nhóm tự ghi (ngoài đơn hàng mua trong app).</summary>
public class GroupExpense
{
    public int Id { get; set; }
    public int GroupId { get; set; }
    public Group? Group { get; set; }
    public string Type { get; set; } = ExpenseType.Expense;
    public string Title { get; set; } = "";
    public decimal Amount { get; set; }
    public string Category { get; set; } = "Khác";
    /// <summary>Người trả tiền (khoản chi) hoặc người giữ tiền (khoản thu).</summary>
    public int PaidById { get; set; }
    public User? PaidBy { get; set; }
    public DateTime Date { get; set; } = DateTime.Today;
    public string SplitMode { get; set; } = Models.SplitMode.Equal;
    public string? Note { get; set; }
    /// <summary>Ảnh hóa đơn / biên lai đính kèm (đường dẫn /uploads/receipts/...).</summary>
    public string? ReceiptUrl { get; set; }
    public int CreatedById { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    public ICollection<GroupExpenseShare> Shares { get; set; } = [];
}

/// <summary>Bảng GroupExpenseShares: mỗi người phải chịu bao nhiêu trong một khoản.</summary>
public class GroupExpenseShare
{
    public int Id { get; set; }
    public int ExpenseId { get; set; }
    public GroupExpense? Expense { get; set; }
    public int UserId { get; set; }
    public User? User { get; set; }
    /// <summary>Giá trị nhập (số tiền / phần trăm / số phần, tùy cách chia).</summary>
    public decimal Value { get; set; }
    /// <summary>Số tiền người này phải chịu (server tính).</summary>
    public decimal Amount { get; set; }
}

/// <summary>Bảng Settlements: trả nợ giữa hai thành viên. Người nợ ghi "đã trả", người nhận xác nhận.</summary>
public class Settlement
{
    public int Id { get; set; }
    public int GroupId { get; set; }
    public Group? Group { get; set; }
    public int FromUserId { get; set; }
    public User? FromUser { get; set; }
    public int ToUserId { get; set; }
    public User? ToUser { get; set; }
    public decimal Amount { get; set; }
    public string? Note { get; set; }
    /// <summary>Pending (chờ người nhận xác nhận) / Confirmed</summary>
    public string Status { get; set; } = "Pending";
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    public DateTime? ConfirmedAt { get; set; }
}

/// <summary>Bảng GroupCategoryBudgets: hạn mức chi mỗi tháng cho từng danh mục.</summary>
public class GroupCategoryBudget
{
    public int Id { get; set; }
    public int GroupId { get; set; }
    public Group? Group { get; set; }
    public string Category { get; set; } = "";
    public decimal MonthlyLimit { get; set; }
}

/// <summary>Bảng GroupBudgetAlerts: đánh dấu đã cảnh báo (mỗi mốc 80% / 100% chỉ báo một lần mỗi kỳ).</summary>
public class GroupBudgetAlert
{
    public int Id { get; set; }
    public int GroupId { get; set; }
    public string Key { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.Now;
}

/// <summary>Bảng GroupActivities: nhật ký hoạt động của nhóm (ai làm gì, lúc nào).</summary>
public class GroupActivity
{
    public int Id { get; set; }
    public int GroupId { get; set; }
    public Group? Group { get; set; }
    public int? UserId { get; set; }
    public User? User { get; set; }
    public string Action { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.Now;
}
