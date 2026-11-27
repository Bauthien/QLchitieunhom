using Microsoft.EntityFrameworkCore;

namespace QLChiTieuNhom.Api.Common;

/// <summary>Kết quả phân trang trả về cho client.</summary>
public record PagedResult<T>(List<T> Items, int Page, int PageSize, int TotalItems, int TotalPages);

public static class PagingExtensions
{
    public static async Task<PagedResult<T>> ToPagedAsync<T>(this IQueryable<T> query, int page, int pageSize)
    {
        page = Math.Max(1, page);
        pageSize = Math.Clamp(pageSize, 1, 100);
        var total = await query.CountAsync();
        var items = await query.Skip((page - 1) * pageSize).Take(pageSize).ToListAsync();
        var totalPages = (int)Math.Ceiling(total / (double)pageSize);
        return new PagedResult<T>(items, page, pageSize, total, totalPages);
    }
}
