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
        "IF COL_LENGTH('Products','PreviousImageUrl') IS NULL ALTER TABLE [Products] ADD [PreviousImageUrl] nvarchar(500) NULL",
        "IF COL_LENGTH('Orders','FormerGroupName') IS NULL ALTER TABLE [Orders] ADD [FormerGroupName] nvarchar(200) NULL",
        "IF COL_LENGTH('Users','TokenVersion') IS NULL ALTER TABLE [Users] ADD [TokenVersion] int NOT NULL CONSTRAINT [DF_Users_TokenVersion] DEFAULT 0",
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
        // Đợt 4: thu chi tự ghi, chia tiền, công nợ, ngân sách danh mục, nhật ký, thông báo, phó nhóm, ảnh nhóm, đổi email
        "IF COL_LENGTH('Groups','WeeklyBudget') IS NULL ALTER TABLE [Groups] ADD [WeeklyBudget] decimal(18,0) NOT NULL CONSTRAINT [DF_Groups_WeeklyBudget] DEFAULT 0",
        "IF COL_LENGTH('Groups','AvatarUrl') IS NULL ALTER TABLE [Groups] ADD [AvatarUrl] nvarchar(max) NULL",
        "IF COL_LENGTH('Groups','StartDate') IS NULL ALTER TABLE [Groups] ADD [StartDate] datetime2 NULL",
        "IF COL_LENGTH('Groups','EndDate') IS NULL ALTER TABLE [Groups] ADD [EndDate] datetime2 NULL",
        "IF COL_LENGTH('GroupMembers','IsCoAdmin') IS NULL ALTER TABLE [GroupMembers] ADD [IsCoAdmin] bit NOT NULL CONSTRAINT [DF_GroupMembers_IsCoAdmin] DEFAULT 0",
        "IF COL_LENGTH('Users','PendingEmail') IS NULL ALTER TABLE [Users] ADD [PendingEmail] nvarchar(150) NULL",
        "IF COL_LENGTH('Users','OtpAttempts') IS NULL ALTER TABLE [Users] ADD [OtpAttempts] int NOT NULL CONSTRAINT [DF_Users_OtpAttempts] DEFAULT 0",
        // Bổ sung: ảnh hóa đơn, ngân sách cá nhân
        "IF COL_LENGTH('Users','PersonalMonthlyBudget') IS NULL ALTER TABLE [Users] ADD [PersonalMonthlyBudget] decimal(18,0) NOT NULL CONSTRAINT [DF_Users_PersonalMonthlyBudget] DEFAULT 0",
        "IF COL_LENGTH('Users','PersonalBudgetAlert') IS NULL ALTER TABLE [Users] ADD [PersonalBudgetAlert] nvarchar(30) NULL",
        """
        IF OBJECT_ID('GroupExpenses') IS NULL
        BEGIN
            CREATE TABLE [GroupExpenses] (
                [Id] int NOT NULL IDENTITY,
                [GroupId] int NOT NULL,
                [Type] nvarchar(20) NOT NULL,
                [Title] nvarchar(200) NOT NULL,
                [Amount] decimal(18,0) NOT NULL,
                [Category] nvarchar(100) NOT NULL,
                [PaidById] int NOT NULL,
                [Date] datetime2 NOT NULL,
                [SplitMode] nvarchar(20) NOT NULL,
                [Note] nvarchar(500) NULL,
                [CreatedById] int NOT NULL,
                [CreatedAt] datetime2 NOT NULL,
                CONSTRAINT [PK_GroupExpenses] PRIMARY KEY ([Id]),
                CONSTRAINT [FK_GroupExpenses_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE CASCADE,
                CONSTRAINT [FK_GroupExpenses_Users_PaidById] FOREIGN KEY ([PaidById]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
            );
            CREATE INDEX [IX_GroupExpenses_GroupId_Date] ON [GroupExpenses] ([GroupId], [Date]);
            CREATE INDEX [IX_GroupExpenses_PaidById] ON [GroupExpenses] ([PaidById]);
        END
        """,
        """
        IF OBJECT_ID('GroupExpenseShares') IS NULL
        BEGIN
            CREATE TABLE [GroupExpenseShares] (
                [Id] int NOT NULL IDENTITY,
                [ExpenseId] int NOT NULL,
                [UserId] int NOT NULL,
                [Value] decimal(18,2) NOT NULL,
                [Amount] decimal(18,0) NOT NULL,
                CONSTRAINT [PK_GroupExpenseShares] PRIMARY KEY ([Id]),
                CONSTRAINT [FK_GroupExpenseShares_GroupExpenses_ExpenseId] FOREIGN KEY ([ExpenseId]) REFERENCES [GroupExpenses] ([Id]) ON DELETE CASCADE,
                CONSTRAINT [FK_GroupExpenseShares_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
            );
            CREATE INDEX [IX_GroupExpenseShares_ExpenseId] ON [GroupExpenseShares] ([ExpenseId]);
            CREATE INDEX [IX_GroupExpenseShares_UserId] ON [GroupExpenseShares] ([UserId]);
        END
        """,
        """
        IF OBJECT_ID('Settlements') IS NULL
        BEGIN
            CREATE TABLE [Settlements] (
                [Id] int NOT NULL IDENTITY,
                [GroupId] int NOT NULL,
                [FromUserId] int NOT NULL,
                [ToUserId] int NOT NULL,
                [Amount] decimal(18,0) NOT NULL,
                [Note] nvarchar(300) NULL,
                [Status] nvarchar(20) NOT NULL,
                [CreatedAt] datetime2 NOT NULL,
                [ConfirmedAt] datetime2 NULL,
                CONSTRAINT [PK_Settlements] PRIMARY KEY ([Id]),
                CONSTRAINT [FK_Settlements_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE CASCADE,
                CONSTRAINT [FK_Settlements_Users_FromUserId] FOREIGN KEY ([FromUserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
                CONSTRAINT [FK_Settlements_Users_ToUserId] FOREIGN KEY ([ToUserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
            );
            CREATE INDEX [IX_Settlements_FromUserId] ON [Settlements] ([FromUserId]);
            CREATE INDEX [IX_Settlements_GroupId] ON [Settlements] ([GroupId]);
            CREATE INDEX [IX_Settlements_ToUserId] ON [Settlements] ([ToUserId]);
        END
        """,
        """
        IF OBJECT_ID('GroupCategoryBudgets') IS NULL
        BEGIN
            CREATE TABLE [GroupCategoryBudgets] (
                [Id] int NOT NULL IDENTITY,
                [GroupId] int NOT NULL,
                [Category] nvarchar(100) NOT NULL,
                [MonthlyLimit] decimal(18,0) NOT NULL,
                CONSTRAINT [PK_GroupCategoryBudgets] PRIMARY KEY ([Id]),
                CONSTRAINT [FK_GroupCategoryBudgets_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE CASCADE
            );
            CREATE UNIQUE INDEX [IX_GroupCategoryBudgets_GroupId_Category] ON [GroupCategoryBudgets] ([GroupId], [Category]);
        END
        """,
        """
        IF OBJECT_ID('GroupBudgetAlerts') IS NULL
        BEGIN
            CREATE TABLE [GroupBudgetAlerts] (
                [Id] int NOT NULL IDENTITY,
                [GroupId] int NOT NULL,
                [Key] nvarchar(150) NOT NULL,
                [CreatedAt] datetime2 NOT NULL,
                CONSTRAINT [PK_GroupBudgetAlerts] PRIMARY KEY ([Id]),
                CONSTRAINT [FK_GroupBudgetAlerts_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE CASCADE
            );
            CREATE UNIQUE INDEX [IX_GroupBudgetAlerts_GroupId_Key] ON [GroupBudgetAlerts] ([GroupId], [Key]);
        END
        """,
        """
        IF OBJECT_ID('GroupActivities') IS NULL
        BEGIN
            CREATE TABLE [GroupActivities] (
                [Id] int NOT NULL IDENTITY,
                [GroupId] int NOT NULL,
                [UserId] int NULL,
                [Action] nvarchar(500) NOT NULL,
                [CreatedAt] datetime2 NOT NULL,
                CONSTRAINT [PK_GroupActivities] PRIMARY KEY ([Id]),
                CONSTRAINT [FK_GroupActivities_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE CASCADE,
                CONSTRAINT [FK_GroupActivities_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE SET NULL
            );
            CREATE INDEX [IX_GroupActivities_GroupId_CreatedAt] ON [GroupActivities] ([GroupId], [CreatedAt]);
            CREATE INDEX [IX_GroupActivities_UserId] ON [GroupActivities] ([UserId]);
        END
        """,
        """
        IF OBJECT_ID('Notifications') IS NULL
        BEGIN
            CREATE TABLE [Notifications] (
                [Id] int NOT NULL IDENTITY,
                [UserId] int NOT NULL,
                [Type] nvarchar(20) NOT NULL,
                [Title] nvarchar(200) NOT NULL,
                [Body] nvarchar(500) NULL,
                [Link] nvarchar(100) NULL,
                [IsRead] bit NOT NULL,
                [CreatedAt] datetime2 NOT NULL,
                CONSTRAINT [PK_Notifications] PRIMARY KEY ([Id]),
                CONSTRAINT [FK_Notifications_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE CASCADE
            );
            CREATE INDEX [IX_Notifications_UserId_IsRead_CreatedAt] ON [Notifications] ([UserId], [IsRead], [CreatedAt]);
        END
        """,
        "IF COL_LENGTH('GroupExpenses','ReceiptUrl') IS NULL ALTER TABLE [GroupExpenses] ADD [ReceiptUrl] nvarchar(max) NULL",
        // Lịch sử vào / rời nhóm
        """
        IF OBJECT_ID('GroupMemberPeriods') IS NULL
        BEGIN
            CREATE TABLE [GroupMemberPeriods] (
                [Id] int NOT NULL IDENTITY,
                [GroupId] int NOT NULL,
                [UserId] int NOT NULL,
                [JoinedAt] datetime2 NOT NULL,
                [LeftAt] datetime2 NULL,
                CONSTRAINT [PK_GroupMemberPeriods] PRIMARY KEY ([Id]),
                CONSTRAINT [FK_GroupMemberPeriods_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE CASCADE,
                CONSTRAINT [FK_GroupMemberPeriods_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
            );
            CREATE INDEX [IX_GroupMemberPeriods_GroupId_UserId] ON [GroupMemberPeriods] ([GroupId], [UserId]);
            CREATE INDEX [IX_GroupMemberPeriods_UserId] ON [GroupMemberPeriods] ([UserId]);
        END
        """,
    ];

    /// <summary>Thành viên hiện tại chưa có lịch sử (dữ liệu tạo trước khi có bảng lịch sử) thì thêm một khoảng đang mở.</summary>
    public static Task BackfillAsync(AppDbContext db) => db.Database.ExecuteSqlRawAsync("""
        INSERT INTO [GroupMemberPeriods] ([GroupId], [UserId], [JoinedAt], [LeftAt])
        SELECT m.[GroupId], m.[UserId], m.[JoinedAt], NULL FROM [GroupMembers] m
        WHERE NOT EXISTS (SELECT 1 FROM [GroupMemberPeriods] p WHERE p.[GroupId] = m.[GroupId] AND p.[UserId] = m.[UserId] AND p.[LeftAt] IS NULL)
        """);

    public static async Task RunAsync(AppDbContext db)
    {
        foreach (var sql in Steps) await db.Database.ExecuteSqlRawAsync(sql);
    }
}
