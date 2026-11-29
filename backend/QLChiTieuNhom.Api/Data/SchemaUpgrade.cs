using Microsoft.EntityFrameworkCore;

namespace QLChiTieuNhom.Api.Data;

/// <summary>
/// EnsureCreated chỉ tạo database khi chưa có, không thêm cột mới vào database cũ.
/// Lớp này bổ sung các cột / bảng của phiên bản mới cho database đã tạo trước đó,
/// để chạy bản mới không phải xóa database (dữ liệu cũ giữ nguyên). Chạy nhiều lần không sao.
/// </summary>
public static class SchemaUpgrade
{
    private static readonly string[] Steps =
    [
        // Đợt 2: quỹ nhóm
        "IF COL_LENGTH('Groups','FundBalance') IS NULL ALTER TABLE [Groups] ADD [FundBalance] decimal(18,0) NOT NULL CONSTRAINT [DF_Groups_FundBalance] DEFAULT 0",
        """
        IF OBJECT_ID('GroupFundTransactions') IS NULL
        BEGIN
            CREATE TABLE [GroupFundTransactions] (
                [Id] int IDENTITY(1,1) NOT NULL CONSTRAINT [PK_GroupFundTransactions] PRIMARY KEY,
                [Code] nvarchar(20) NOT NULL,
                [GroupId] int NOT NULL CONSTRAINT [FK_GroupFundTransactions_Groups_GroupId] REFERENCES [Groups]([Id]) ON DELETE CASCADE,
                [UserId] int NOT NULL CONSTRAINT [FK_GroupFundTransactions_Users_UserId] REFERENCES [Users]([Id]),
                [Type] nvarchar(20) NOT NULL,
                [Amount] decimal(18,0) NOT NULL,
                [Status] nvarchar(20) NOT NULL,
                [OrderId] int NULL,
                [Note] nvarchar(300) NULL,
                [CreatedAt] datetime2 NOT NULL,
                [CompletedAt] datetime2 NULL
            );
            CREATE UNIQUE INDEX [IX_GroupFundTransactions_Code] ON [GroupFundTransactions]([Code]);
            CREATE INDEX [IX_GroupFundTransactions_GroupId] ON [GroupFundTransactions]([GroupId]);
            CREATE INDEX [IX_GroupFundTransactions_UserId] ON [GroupFundTransactions]([UserId]);
        END
        """,
        // Đợt 2: hủy đơn có lý do, trả hàng, hoàn tiền
        "IF COL_LENGTH('Orders','CancelReason') IS NULL ALTER TABLE [Orders] ADD [CancelReason] nvarchar(500) NULL",
        "IF COL_LENGTH('Orders','CancelledBy') IS NULL ALTER TABLE [Orders] ADD [CancelledBy] nvarchar(20) NULL",
        "IF COL_LENGTH('Orders','CompletedAt') IS NULL ALTER TABLE [Orders] ADD [CompletedAt] datetime2 NULL",
        "IF COL_LENGTH('Orders','ReturnStatus') IS NULL ALTER TABLE [Orders] ADD [ReturnStatus] nvarchar(20) NULL",
        "IF COL_LENGTH('Orders','ReturnReason') IS NULL ALTER TABLE [Orders] ADD [ReturnReason] nvarchar(500) NULL",
        "IF COL_LENGTH('Orders','ReturnImages') IS NULL ALTER TABLE [Orders] ADD [ReturnImages] nvarchar(1000) NULL",
        "IF COL_LENGTH('Orders','ReturnRequestedAt') IS NULL ALTER TABLE [Orders] ADD [ReturnRequestedAt] datetime2 NULL",
        "IF COL_LENGTH('Orders','ReturnNote') IS NULL ALTER TABLE [Orders] ADD [ReturnNote] nvarchar(500) NULL",
        "IF COL_LENGTH('Orders','RefundStatus') IS NULL ALTER TABLE [Orders] ADD [RefundStatus] nvarchar(20) NULL",
        "IF COL_LENGTH('Orders','RefundAmount') IS NULL ALTER TABLE [Orders] ADD [RefundAmount] decimal(18,0) NULL",
        "IF COL_LENGTH('Orders','RefundedAt') IS NULL ALTER TABLE [Orders] ADD [RefundedAt] datetime2 NULL",
        // Đợt 3: bạn bè
        """
        IF OBJECT_ID('Friendships') IS NULL
        BEGIN
            CREATE TABLE [Friendships] (
                [Id] int IDENTITY(1,1) NOT NULL CONSTRAINT [PK_Friendships] PRIMARY KEY,
                [RequesterId] int NOT NULL CONSTRAINT [FK_Friendships_Users_RequesterId] REFERENCES [Users]([Id]),
                [AddresseeId] int NOT NULL CONSTRAINT [FK_Friendships_Users_AddresseeId] REFERENCES [Users]([Id]),
                [Status] nvarchar(20) NOT NULL,
                [CreatedAt] datetime2 NOT NULL,
                [RespondedAt] datetime2 NULL
            );
            CREATE UNIQUE INDEX [IX_Friendships_RequesterId_AddresseeId] ON [Friendships]([RequesterId], [AddresseeId]);
            CREATE INDEX [IX_Friendships_AddresseeId] ON [Friendships]([AddresseeId]);
        END
        """,
    ];

    public static async Task RunAsync(AppDbContext db)
    {
        foreach (var sql in Steps) await db.Database.ExecuteSqlRawAsync(sql);
    }
}
