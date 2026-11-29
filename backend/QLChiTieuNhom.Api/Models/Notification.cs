namespace QLChiTieuNhom.Api.Models;

/// <summary>Bảng Notifications: thông báo trong app (chuông thông báo).</summary>
public class Notification
{
    public int Id { get; set; }
    public int UserId { get; set; }
    public User? User { get; set; }
    /// <summary>order / group / friend / budget / fund / expense / settlement</summary>
    public string Type { get; set; } = "";
    public string Title { get; set; } = "";
    public string? Body { get; set; }
    /// <summary>Mở gì khi bấm: "order:12", "group:3", "friends"...</summary>
    public string? Link { get; set; }
    public bool IsRead { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.Now;
}
