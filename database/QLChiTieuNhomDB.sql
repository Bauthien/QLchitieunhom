-- =============================================
-- CSDL: QLChiTieuNhomDB (SQL Server)
-- Ghi chú: KHÔNG bắt buộc chạy file này. Backend tự tạo database + dữ liệu mẫu
-- khi chạy lần đầu. File dùng để xem cấu trúc bảng trong SSMS / đưa vào báo cáo.
-- =============================================
IF DB_ID('QLChiTieuNhomDB') IS NULL
    CREATE DATABASE QLChiTieuNhomDB COLLATE Latin1_General_100_CI_AI;
GO
USE QLChiTieuNhomDB;
GO


CREATE TABLE [Categories] (
    [Id] int NOT NULL IDENTITY,
    [Name] nvarchar(100) NOT NULL,
    [Description] nvarchar(500) NULL,
    [ImageUrl] nvarchar(max) NULL,
    [CreatedAt] datetime2 NOT NULL,
    CONSTRAINT [PK_Categories] PRIMARY KEY ([Id])
);
GO


CREATE TABLE [Users] (
    [Id] int NOT NULL IDENTITY,
    [FullName] nvarchar(100) NOT NULL,
    [Email] nvarchar(150) NOT NULL,
    [PasswordHash] nvarchar(max) NULL,
    [Phone] nvarchar(20) NULL,
    [Address] nvarchar(300) NULL,
    [AvatarUrl] nvarchar(max) NULL,
    [Role] nvarchar(20) NOT NULL,
    [IsEmailVerified] bit NOT NULL,
    [IsLocked] bit NOT NULL,
    [Provider] nvarchar(20) NOT NULL,
    [OtpCode] nvarchar(10) NULL,
    [OtpPurpose] nvarchar(20) NULL,
    [OtpExpiresAt] datetime2 NULL,
    [OtpAttempts] int NOT NULL DEFAULT 0,
    [TokenVersion] int NOT NULL DEFAULT 0,
    [PendingEmail] nvarchar(150) NULL,
    [PersonalMonthlyBudget] decimal(18,0) NOT NULL,
    [PersonalBudgetAlert] nvarchar(30) NULL,
    [CreatedAt] datetime2 NOT NULL,
    CONSTRAINT [PK_Users] PRIMARY KEY ([Id])
);
GO


CREATE TABLE [Products] (
    [Id] int NOT NULL IDENTITY,
    [Name] nvarchar(200) NOT NULL,
    [Description] nvarchar(max) NULL,
    [Price] decimal(18,0) NOT NULL,
    [Stock] int NOT NULL,
    [Unit] nvarchar(30) NOT NULL,
    [ImageUrl] nvarchar(max) NULL,
    [PreviousImageUrl] nvarchar(max) NULL,
    [CategoryId] int NOT NULL,
    [CreatedAt] datetime2 NOT NULL,
    [UpdatedAt] datetime2 NULL,
    CONSTRAINT [PK_Products] PRIMARY KEY ([Id]),
    CONSTRAINT [FK_Products_Categories_CategoryId] FOREIGN KEY ([CategoryId]) REFERENCES [Categories] ([Id]) ON DELETE NO ACTION
);
GO


CREATE TABLE [Friendships] (
    [Id] int NOT NULL IDENTITY,
    [RequesterId] int NOT NULL,
    [AddresseeId] int NOT NULL,
    [Status] nvarchar(20) NOT NULL,
    [CreatedAt] datetime2 NOT NULL,
    [RespondedAt] datetime2 NULL,
    CONSTRAINT [PK_Friendships] PRIMARY KEY ([Id]),
    CONSTRAINT [FK_Friendships_Users_AddresseeId] FOREIGN KEY ([AddresseeId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
    CONSTRAINT [FK_Friendships_Users_RequesterId] FOREIGN KEY ([RequesterId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
);
GO


CREATE TABLE [Groups] (
    [Id] int NOT NULL IDENTITY,
    [Name] nvarchar(100) NOT NULL,
    [Description] nvarchar(max) NULL,
    [InviteCode] nvarchar(10) NOT NULL,
    [MonthlyBudget] decimal(18,0) NOT NULL,
    [FundBalance] decimal(18,0) NOT NULL,
    [WeeklyBudget] decimal(18,0) NOT NULL,
    [AvatarUrl] nvarchar(max) NULL,
    [StartDate] datetime2 NULL,
    [EndDate] datetime2 NULL,
    [OwnerId] int NOT NULL,
    [CreatedAt] datetime2 NOT NULL,
    CONSTRAINT [PK_Groups] PRIMARY KEY ([Id]),
    CONSTRAINT [FK_Groups_Users_OwnerId] FOREIGN KEY ([OwnerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
);
GO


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
GO


CREATE TABLE [CartItems] (
    [Id] int NOT NULL IDENTITY,
    [UserId] int NOT NULL,
    [ProductId] int NOT NULL,
    [Quantity] int NOT NULL,
    [AddedAt] datetime2 NOT NULL,
    CONSTRAINT [PK_CartItems] PRIMARY KEY ([Id]),
    CONSTRAINT [FK_CartItems_Products_ProductId] FOREIGN KEY ([ProductId]) REFERENCES [Products] ([Id]) ON DELETE CASCADE,
    CONSTRAINT [FK_CartItems_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE CASCADE
);
GO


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
GO


CREATE TABLE [GroupBudgetAlerts] (
    [Id] int NOT NULL IDENTITY,
    [GroupId] int NOT NULL,
    [Key] nvarchar(150) NOT NULL,
    [CreatedAt] datetime2 NOT NULL,
    CONSTRAINT [PK_GroupBudgetAlerts] PRIMARY KEY ([Id]),
    CONSTRAINT [FK_GroupBudgetAlerts_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE CASCADE
);
GO


CREATE TABLE [GroupCategoryBudgets] (
    [Id] int NOT NULL IDENTITY,
    [GroupId] int NOT NULL,
    [Category] nvarchar(100) NOT NULL,
    [MonthlyLimit] decimal(18,0) NOT NULL,
    CONSTRAINT [PK_GroupCategoryBudgets] PRIMARY KEY ([Id]),
    CONSTRAINT [FK_GroupCategoryBudgets_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE CASCADE
);
GO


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
    [ReceiptUrl] nvarchar(max) NULL,
    [CreatedById] int NOT NULL,
    [CreatedAt] datetime2 NOT NULL,
    CONSTRAINT [PK_GroupExpenses] PRIMARY KEY ([Id]),
    CONSTRAINT [FK_GroupExpenses_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE CASCADE,
    CONSTRAINT [FK_GroupExpenses_Users_PaidById] FOREIGN KEY ([PaidById]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
);
GO


CREATE TABLE [GroupFundTransactions] (
    [Id] int NOT NULL IDENTITY,
    [Code] nvarchar(20) NOT NULL,
    [GroupId] int NOT NULL,
    [UserId] int NOT NULL,
    [Type] nvarchar(20) NOT NULL,
    [Amount] decimal(18,0) NOT NULL,
    [Status] nvarchar(20) NOT NULL,
    [OrderId] int NULL,
    [Note] nvarchar(300) NULL,
    [CreatedAt] datetime2 NOT NULL,
    [CompletedAt] datetime2 NULL,
    CONSTRAINT [PK_GroupFundTransactions] PRIMARY KEY ([Id]),
    CONSTRAINT [FK_GroupFundTransactions_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE CASCADE,
    CONSTRAINT [FK_GroupFundTransactions_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
);
GO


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
GO


CREATE TABLE [GroupMembers] (
    [GroupId] int NOT NULL,
    [UserId] int NOT NULL,
    [JoinedAt] datetime2 NOT NULL,
    [IsCoAdmin] bit NOT NULL,
    CONSTRAINT [PK_GroupMembers] PRIMARY KEY ([GroupId], [UserId]),
    CONSTRAINT [FK_GroupMembers_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE CASCADE,
    CONSTRAINT [FK_GroupMembers_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE CASCADE
);
GO


CREATE TABLE [Orders] (
    [Id] int NOT NULL IDENTITY,
    [FormerGroupName] nvarchar(200) NULL,
    [Code] nvarchar(20) NOT NULL,
    [UserId] int NOT NULL,
    [GroupId] int NULL,
    [ReceiverName] nvarchar(100) NOT NULL,
    [Phone] nvarchar(20) NOT NULL,
    [Address] nvarchar(300) NOT NULL,
    [Note] nvarchar(500) NULL,
    [TotalAmount] decimal(18,0) NOT NULL,
    [PaymentMethod] nvarchar(20) NOT NULL,
    [IsPaid] bit NOT NULL,
    [PaidAt] datetime2 NULL,
    [Status] nvarchar(20) NOT NULL,
    [CreatedAt] datetime2 NOT NULL,
    [UpdatedAt] datetime2 NULL,
    [CancelReason] nvarchar(500) NULL,
    [CancelledBy] nvarchar(20) NULL,
    [CompletedAt] datetime2 NULL,
    [ReturnStatus] nvarchar(20) NULL,
    [ReturnReason] nvarchar(500) NULL,
    [ReturnImages] nvarchar(1000) NULL,
    [ReturnRequestedAt] datetime2 NULL,
    [ReturnNote] nvarchar(500) NULL,
    [RefundStatus] nvarchar(20) NULL,
    [RefundAmount] decimal(18,0) NULL,
    [RefundedAt] datetime2 NULL,
    CONSTRAINT [PK_Orders] PRIMARY KEY ([Id]),
    CONSTRAINT [FK_Orders_Groups_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [Groups] ([Id]) ON DELETE SET NULL,
    CONSTRAINT [FK_Orders_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
);
GO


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
GO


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
GO


CREATE TABLE [OrderItems] (
    [Id] int NOT NULL IDENTITY,
    [OrderId] int NOT NULL,
    [ProductId] int NOT NULL,
    [ProductName] nvarchar(200) NOT NULL,
    [ProductImage] nvarchar(max) NULL,
    [UnitPrice] decimal(18,0) NOT NULL,
    [Quantity] int NOT NULL,
    CONSTRAINT [PK_OrderItems] PRIMARY KEY ([Id]),
    CONSTRAINT [FK_OrderItems_Orders_OrderId] FOREIGN KEY ([OrderId]) REFERENCES [Orders] ([Id]) ON DELETE CASCADE,
    CONSTRAINT [FK_OrderItems_Products_ProductId] FOREIGN KEY ([ProductId]) REFERENCES [Products] ([Id]) ON DELETE NO ACTION
);
GO


CREATE INDEX [IX_CartItems_ProductId] ON [CartItems] ([ProductId]);
GO


CREATE UNIQUE INDEX [IX_CartItems_UserId_ProductId] ON [CartItems] ([UserId], [ProductId]);
GO


CREATE UNIQUE INDEX [IX_Categories_Name] ON [Categories] ([Name]);
GO


CREATE INDEX [IX_Friendships_AddresseeId] ON [Friendships] ([AddresseeId]);
GO


CREATE UNIQUE INDEX [IX_Friendships_RequesterId_AddresseeId] ON [Friendships] ([RequesterId], [AddresseeId]);
GO


CREATE INDEX [IX_GroupActivities_GroupId_CreatedAt] ON [GroupActivities] ([GroupId], [CreatedAt]);
GO


CREATE INDEX [IX_GroupActivities_UserId] ON [GroupActivities] ([UserId]);
GO


CREATE UNIQUE INDEX [IX_GroupBudgetAlerts_GroupId_Key] ON [GroupBudgetAlerts] ([GroupId], [Key]);
GO


CREATE UNIQUE INDEX [IX_GroupCategoryBudgets_GroupId_Category] ON [GroupCategoryBudgets] ([GroupId], [Category]);
GO


CREATE INDEX [IX_GroupExpenses_GroupId_Date] ON [GroupExpenses] ([GroupId], [Date]);
GO


CREATE INDEX [IX_GroupExpenses_PaidById] ON [GroupExpenses] ([PaidById]);
GO


CREATE INDEX [IX_GroupExpenseShares_ExpenseId] ON [GroupExpenseShares] ([ExpenseId]);
GO


CREATE INDEX [IX_GroupExpenseShares_UserId] ON [GroupExpenseShares] ([UserId]);
GO


CREATE UNIQUE INDEX [IX_GroupFundTransactions_Code] ON [GroupFundTransactions] ([Code]);
GO


CREATE INDEX [IX_GroupFundTransactions_GroupId] ON [GroupFundTransactions] ([GroupId]);
GO


CREATE INDEX [IX_GroupFundTransactions_UserId] ON [GroupFundTransactions] ([UserId]);
GO


CREATE INDEX [IX_GroupMemberPeriods_GroupId_UserId] ON [GroupMemberPeriods] ([GroupId], [UserId]);
GO


CREATE INDEX [IX_GroupMemberPeriods_UserId] ON [GroupMemberPeriods] ([UserId]);
GO


CREATE INDEX [IX_GroupMembers_UserId] ON [GroupMembers] ([UserId]);
GO


CREATE UNIQUE INDEX [IX_Groups_InviteCode] ON [Groups] ([InviteCode]);
GO


CREATE INDEX [IX_Groups_OwnerId] ON [Groups] ([OwnerId]);
GO


CREATE INDEX [IX_Notifications_UserId_IsRead_CreatedAt] ON [Notifications] ([UserId], [IsRead], [CreatedAt]);
GO


CREATE INDEX [IX_OrderItems_OrderId] ON [OrderItems] ([OrderId]);
GO


CREATE INDEX [IX_OrderItems_ProductId] ON [OrderItems] ([ProductId]);
GO


CREATE UNIQUE INDEX [IX_Orders_Code] ON [Orders] ([Code]);
GO


CREATE INDEX [IX_Orders_GroupId] ON [Orders] ([GroupId]);
GO


CREATE INDEX [IX_Orders_UserId] ON [Orders] ([UserId]);
GO


CREATE INDEX [IX_Products_CategoryId] ON [Products] ([CategoryId]);
GO


CREATE INDEX [IX_Settlements_FromUserId] ON [Settlements] ([FromUserId]);
GO


CREATE INDEX [IX_Settlements_GroupId] ON [Settlements] ([GroupId]);
GO


CREATE INDEX [IX_Settlements_ToUserId] ON [Settlements] ([ToUserId]);
GO


CREATE UNIQUE INDEX [IX_Users_Email] ON [Users] ([Email]);
GO


