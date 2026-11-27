namespace QLChiTieuNhom.Api.Services;

/// <summary>
/// Lưu ảnh upload vào thư mục wwwroot/uploads/{folder}/ và trả về đường dẫn "/uploads/...".
/// Có hàm xóa ảnh để dùng khi xóa / thay ảnh mới.
/// </summary>
public class FileStorageService(IWebHostEnvironment env)
{
    private static readonly string[] AllowedExt = [".jpg", ".jpeg", ".png", ".gif", ".webp"];
    private const long MaxSize = 5 * 1024 * 1024;

    public async Task<string> SaveImageAsync(IFormFile file, string folder)
    {
        var ext = Path.GetExtension(file.FileName).ToLowerInvariant();
        if (!AllowedExt.Contains(ext)) throw new InvalidOperationException("Chỉ chấp nhận ảnh JPG, PNG, GIF, WEBP");
        if (file.Length > MaxSize) throw new InvalidOperationException("Ảnh tối đa 5MB");

        var dir = Path.Combine(WebRoot, "uploads", folder);
        Directory.CreateDirectory(dir);
        var name = $"{Guid.NewGuid():N}{ext}";
        await using var stream = File.Create(Path.Combine(dir, name));
        await file.CopyToAsync(stream);
        return $"/uploads/{folder}/{name}";
    }

    public void Delete(string? url)
    {
        if (string.IsNullOrEmpty(url) || !url.StartsWith("/uploads/")) return;
        var path = Path.GetFullPath(Path.Combine(WebRoot, url.TrimStart('/')));
        if (path.StartsWith(Path.GetFullPath(WebRoot)) && File.Exists(path)) File.Delete(path);
    }

    private string WebRoot => env.WebRootPath ?? Path.Combine(env.ContentRootPath, "wwwroot");
}
