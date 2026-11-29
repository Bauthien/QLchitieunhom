namespace QLChiTieuNhom.Api.Models;

public static class FriendStatus
{
    public const string Pending = "Pending";   // đã gửi lời mời, chờ người kia đồng ý
    public const string Accepted = "Accepted"; // đã là bạn bè
}

/// <summary>
/// Bảng Friendships: quan hệ bạn bè. Mỗi cặp người chỉ có một dòng:
/// RequesterId gửi lời mời, AddresseeId nhận lời mời.
/// </summary>
public class Friendship
{
    public int Id { get; set; }
    public int RequesterId { get; set; }
    public User? Requester { get; set; }
    public int AddresseeId { get; set; }
    public User? Addressee { get; set; }
    public string Status { get; set; } = FriendStatus.Pending;
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    public DateTime? RespondedAt { get; set; }
}
