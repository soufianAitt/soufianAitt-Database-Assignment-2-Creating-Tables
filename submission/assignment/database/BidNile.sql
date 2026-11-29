SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO

IF DB_ID(N'BidNile') IS NULL
    CREATE DATABASE BidNile;
GO

USE BidNile;
GO

/* =====================================================================
   TASK 2 - CREATE  (4 schemas, all tables, every constraint except FKs)
   ===================================================================== */

-- Schemas (CREATE SCHEMA must be alone in its batch)
CREATE SCHEMA Membership;   -- people and their money
GO
CREATE SCHEMA Logistics;    -- warehouses and staff
GO
CREATE SCHEMA Catalog;      -- categories, items, photos
GO
CREATE SCHEMA Sales;        -- auctions, bids, followers
GO

------------------------------------------------------------------------
-- Membership.City  (INT IDENTITY PK, CHAR(2), composite UNIQUE, CHECK IN)
------------------------------------------------------------------------
CREATE TABLE Membership.City
(
    CityId       INT          IDENTITY(1,1) NOT NULL,
    Name         NVARCHAR(60) NOT NULL,                 -- Arabic or English
    CountryCode  CHAR(2)      NOT NULL,                 -- EG / SA / AE
    CONSTRAINT PK_City                  PRIMARY KEY (CityId),
    CONSTRAINT UQ_City_CountryCode_Name UNIQUE (CountryCode, Name),
    CONSTRAINT CK_City_CountryCode      CHECK (CountryCode IN ('EG', 'SA', 'AE'))
);
GO

------------------------------------------------------------------------
-- Membership.Member  (GUID PK with default, DATE, BIT, DATETIME2(3))
------------------------------------------------------------------------
CREATE TABLE Membership.Member
(
    MemberId      UNIQUEIDENTIFIER NOT NULL
                  CONSTRAINT DF_Member_MemberId DEFAULT NEWID(),     -- app may supply its own
    FullName      NVARCHAR(100)    NOT NULL,                         -- as written on the ID
    Email         VARCHAR(254)     NOT NULL,                         -- Latin only
    Mobile        VARCHAR(16)      NOT NULL,                         -- +201001234567
    NationalId    VARCHAR(20)      NOT NULL,                         -- letters + digits
    BirthDate     DATE             NOT NULL,
    IsVerified    BIT              NOT NULL
                  CONSTRAINT DF_Member_IsVerified DEFAULT 0,
    RegisteredAt  DATETIME2(3)     NOT NULL
                  CONSTRAINT DF_Member_RegisteredAt DEFAULT SYSUTCDATETIME(),
    CityId        INT              NOT NULL,                         -- FK in 3.1
    InvitedById   UNIQUEIDENTIFIER NULL,                             -- recursive FK in 3.1
    CONSTRAINT PK_Member             PRIMARY KEY (MemberId),
    CONSTRAINT UQ_Member_Email       UNIQUE (Email),
    CONSTRAINT UQ_Member_NationalId  UNIQUE (NationalId),
    CONSTRAINT CK_Member_Mobile      CHECK (Mobile LIKE '+[0-9]%'
                                            AND SUBSTRING(Mobile, 2, 15) NOT LIKE '%[^0-9]%'),
    CONSTRAINT CK_Member_NationalId  CHECK (NationalId NOT LIKE '%[^A-Za-z0-9]%'),
    CONSTRAINT CK_Member_BirthDate   CHECK (BirthDate <= DATEADD(YEAR, -18, CAST(GETDATE() AS DATE))),  -- 18+
    CONSTRAINT CK_Member_NotSelfInvited CHECK (InvitedById IS NULL OR InvitedById <> MemberId)           -- table-level
);
GO

------------------------------------------------------------------------
-- Membership.Wallet  (1:1 with Member: PK = MemberId, DECIMAL, CHAR(3))
------------------------------------------------------------------------
CREATE TABLE Membership.Wallet
(
    MemberId    UNIQUEIDENTIFIER NOT NULL,              -- PK + FK (3.1)
    Balance     DECIMAL(12,2)    NOT NULL
                CONSTRAINT DF_Wallet_Balance DEFAULT 0             -- up to 9,999,999,999.99
                CONSTRAINT CK_Wallet_Balance CHECK (Balance >= 0), -- column-level CHECK
    HeldAmount  DECIMAL(12,2)    NOT NULL
                CONSTRAINT DF_Wallet_HeldAmount DEFAULT 0
                CONSTRAINT CK_Wallet_HeldAmount CHECK (HeldAmount >= 0), -- column-level CHECK
    Currency    CHAR(3)          NOT NULL
                CONSTRAINT DF_Wallet_Currency DEFAULT 'EGP',  -- DEFAULT constant
    UpdatedAt   DATETIME2(3)     NOT NULL
                CONSTRAINT DF_Wallet_UpdatedAt DEFAULT SYSUTCDATETIME(),   -- DEFAULT function
    CONSTRAINT PK_Wallet                PRIMARY KEY (MemberId),
    CONSTRAINT CK_Wallet_HeldWithinBalance CHECK (HeldAmount <= Balance)   -- table-level: compares 2 columns
);
GO

------------------------------------------------------------------------
-- Logistics.Warehouse  (FLOAT GPS, circular relationship with Employee)
------------------------------------------------------------------------
CREATE TABLE Logistics.Warehouse
(
    WarehouseId   INT           IDENTITY(1,1) NOT NULL,
    Name          NVARCHAR(80)  NOT NULL,
    Capacity      INT           NOT NULL,                 -- items; renamed MaxItems in 3.4
    CityId        INT           NOT NULL,                 -- FK in 3.1
    Latitude      FLOAT         NOT NULL,                 -- approximate measurement
    Longitude     FLOAT         NOT NULL,
    ManagerId     UNIQUEIDENTIFIER NULL,                  -- circular: FK to Employee added in 3.1
    ManagerSince  DATE          NULL,
    CONSTRAINT PK_Warehouse           PRIMARY KEY (WarehouseId),
    CONSTRAINT UQ_Warehouse_Name      UNIQUE (Name),
    CONSTRAINT CK_Warehouse_Capacity  CHECK (Capacity > 0),
    CONSTRAINT CK_Warehouse_Latitude  CHECK (Latitude  BETWEEN -90  AND 90),
    CONSTRAINT CK_Warehouse_Longitude CHECK (Longitude BETWEEN -180 AND 180),
    CONSTRAINT CK_Warehouse_Manager   CHECK (   (ManagerId IS NULL     AND ManagerSince IS NULL)
                                             OR (ManagerId IS NOT NULL AND ManagerSince IS NOT NULL))
);
GO

-- "A person manages one warehouse at most": a plain UNIQUE would allow only ONE warehouse
-- without a manager (SQL Server treats NULL as a value), so use a filtered unique index.
CREATE UNIQUE INDEX UX_Warehouse_ManagerId
    ON Logistics.Warehouse (ManagerId)
    WHERE ManagerId IS NOT NULL;
GO

------------------------------------------------------------------------
-- Logistics.Employee  (a member who works in exactly one warehouse)
------------------------------------------------------------------------
CREATE TABLE Logistics.Employee
(
    MemberId     UNIQUEIDENTIFIER NOT NULL,               -- PK + FK to Member (3.1)
    WarehouseId  INT              NOT NULL,               -- FK to Warehouse (3.1)
    CONSTRAINT PK_Employee PRIMARY KEY (MemberId)
);
GO

------------------------------------------------------------------------
-- Catalog.Category  (INT PK WITHOUT identity, recursive, DECIMAL(4,2))
------------------------------------------------------------------------
CREATE TABLE Catalog.Category
(
    CategoryId        INT           NOT NULL,             -- given by merchandising, never generated
    ParentCategoryId  INT           NULL,                 -- NULL = top-level; FK in 3.1
    NameEn            VARCHAR(50)   NOT NULL,
    NameAr            NVARCHAR(50)  NULL,
    CommissionPct     DECIMAL(4,2)  NOT NULL,             -- 7.50 = 7.5 %
    CONSTRAINT PK_Category               PRIMARY KEY (CategoryId),
    CONSTRAINT UQ_Category_NameEn        UNIQUE (NameEn),
    CONSTRAINT CK_Category_CommissionPct CHECK (CommissionPct BETWEEN 0 AND 30),
    CONSTRAINT CK_Category_NotOwnParent  CHECK (ParentCategoryId IS NULL OR ParentCategoryId <> CategoryId)
);
GO

------------------------------------------------------------------------
-- Catalog.Item  (TINYINT, NVARCHAR(MAX), JSON-as-NVARCHAR(MAX))
------------------------------------------------------------------------
CREATE TABLE Catalog.Item
(
    ItemId          INT           IDENTITY(1,1) NOT NULL,
    Title           NVARCHAR(150) NOT NULL,
    Description     NVARCHAR(MAX) NULL,                   -- optional, no fixed length
    ConditionScore  TINYINT       NOT NULL                -- 1 broken ... 10 brand new
                    CONSTRAINT CK_Item_ConditionScore CHECK (ConditionScore BETWEEN 1 AND 10),  -- column-level
    Specifications  NVARCHAR(MAX) NOT NULL,               -- JSON document
    SellerId        UNIQUEIDENTIFIER NOT NULL,            -- FK in 3.1
    InspectorId     UNIQUEIDENTIFIER NULL,                -- FK in 3.1 (not inspected yet = NULL)
    CategoryId      INT           NOT NULL,               -- FK in 3.1
    WarehouseId     INT           NULL,                   -- NULL until the item arrives; FK in 3.1
    ListedAt        DATETIME2(3)  NOT NULL
                    CONSTRAINT DF_Item_ListedAt DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_Item                    PRIMARY KEY (ItemId),
    CONSTRAINT CK_Item_Specifications     CHECK (ISJSON(Specifications) = 1),
    CONSTRAINT CK_Item_SellerNotInspector CHECK (InspectorId IS NULL OR InspectorId <> SellerId)
);
GO

------------------------------------------------------------------------
-- Catalog.ItemPhoto  (weak entity, composite PK)
------------------------------------------------------------------------
CREATE TABLE Catalog.ItemPhoto
(
    ItemId    INT          NOT NULL,                      -- FK in 3.1 (ON DELETE CASCADE)
    Position  TINYINT      NOT NULL,                      -- 1st ... 20th
    Url       VARCHAR(500) NOT NULL,
    IsMain    BIT          NOT NULL
              CONSTRAINT DF_ItemPhoto_IsMain DEFAULT 0,
    CONSTRAINT PK_ItemPhoto          PRIMARY KEY (ItemId, Position),
    CONSTRAINT CK_ItemPhoto_Position CHECK (Position BETWEEN 1 AND 20)
);
GO

------------------------------------------------------------------------
-- Sales.Auction  (DATETIMEOFFSET, CHECK IN, table-level CHECKs)
------------------------------------------------------------------------
CREATE TABLE Sales.Auction
(
    AuctionId      INT            IDENTITY(1,1) NOT NULL,
    ItemId         INT            NOT NULL,               -- FK in 3.1 (an item may have many auctions)
    StartingPrice  DECIMAL(12,2)  NOT NULL,
    ReservePrice   DECIMAL(12,2)  NULL,                   -- hidden, optional
    BidIncrement   DECIMAL(12,2)  NOT NULL
                   CONSTRAINT DF_Auction_BidIncrement DEFAULT 50.00,
    StartsAt       DATETIMEOFFSET(0) NOT NULL,            -- keeps +02:00 / +03:00 / +04:00
    EndsAt         DATETIMEOFFSET(0) NOT NULL,
    Status         VARCHAR(15)    NOT NULL
                   CONSTRAINT DF_Auction_Status DEFAULT 'Draft',
    CONSTRAINT PK_Auction               PRIMARY KEY (AuctionId),
    CONSTRAINT CK_Auction_StartingPrice CHECK (StartingPrice > 0),
    CONSTRAINT CK_Auction_BidIncrement  CHECK (BidIncrement > 0),
    CONSTRAINT CK_Auction_Reserve       CHECK (ReservePrice IS NULL OR ReservePrice >= StartingPrice),
    CONSTRAINT CK_Auction_EndAfterStart CHECK (EndsAt > StartsAt),
    CONSTRAINT CK_Auction_Status        CHECK (Status IN ('Draft', 'Live', 'Ended', 'Cancelled'))
);
GO

------------------------------------------------------------------------
-- Sales.Bid  (BIGINT IDENTITY, composite UNIQUE)
------------------------------------------------------------------------
CREATE TABLE Sales.Bid
(
    BidId      BIGINT        IDENTITY(1,1) NOT NULL,      -- will pass 2.1 billion
    AuctionId  INT           NOT NULL,                    -- FK in 3.1
    MemberId   UNIQUEIDENTIFIER NOT NULL,                 -- the bidder; FK in 3.1
    Amount     DECIMAL(12,2) NOT NULL,
    PlacedAt   DATETIME2(3)  NOT NULL
               CONSTRAINT DF_Bid_PlacedAt DEFAULT SYSUTCDATETIME(),
    IpAddress  VARCHAR(45)   NOT NULL,                    -- IPv4 or IPv6; renamed DeviceIp in 3.4
    CONSTRAINT PK_Bid                 PRIMARY KEY (BidId),
    CONSTRAINT UQ_Bid_AuctionId_Amount UNIQUE (AuctionId, Amount),
    CONSTRAINT CK_Bid_Amount          CHECK (Amount > 0)
);
GO

------------------------------------------------------------------------
-- Sales.AuctionFollower  (M:N link, composite PK) - moved to Marketing in 3.12
------------------------------------------------------------------------
CREATE TABLE Sales.AuctionFollower
(
    AuctionId   INT              NOT NULL,                -- FK in 3.1
    MemberId    UNIQUEIDENTIFIER NOT NULL,                -- FK in 3.1
    FollowedAt  DATETIME2(3)     NOT NULL
                CONSTRAINT DF_AuctionFollower_FollowedAt DEFAULT SYSUTCDATETIME(),
    CONSTRAINT PK_AuctionFollower PRIMARY KEY (AuctionId, MemberId)
);
GO


/* =====================================================================
   TASK 3 - ALTER: the business changes (never drop / re-create a table)
   ===================================================================== */

-- 3.1 Connect everything. All FKs: NO ACTION, except ItemPhoto -> Item (CASCADE).
-- Circular relationship (Warehouse <-> Employee) is only possible here, because
-- both tables now exist.

-- 3.1
ALTER TABLE Membership.Member ADD CONSTRAINT FK_Member_City
    FOREIGN KEY (CityId) REFERENCES Membership.City (CityId);
GO
-- 3.1
ALTER TABLE Membership.Member ADD CONSTRAINT FK_Member_Inviter
    FOREIGN KEY (InvitedById) REFERENCES Membership.Member (MemberId);
GO
-- 3.1
ALTER TABLE Membership.Wallet ADD CONSTRAINT FK_Wallet_Member
    FOREIGN KEY (MemberId) REFERENCES Membership.Member (MemberId);
GO
-- 3.1
ALTER TABLE Logistics.Warehouse ADD CONSTRAINT FK_Warehouse_City
    FOREIGN KEY (CityId) REFERENCES Membership.City (CityId);
GO
-- 3.1
ALTER TABLE Logistics.Employee ADD CONSTRAINT FK_Employee_Member
    FOREIGN KEY (MemberId) REFERENCES Membership.Member (MemberId);
GO
-- 3.1
ALTER TABLE Logistics.Employee ADD CONSTRAINT FK_Employee_Warehouse
    FOREIGN KEY (WarehouseId) REFERENCES Logistics.Warehouse (WarehouseId);
GO
-- 3.1 (closes the circle)
ALTER TABLE Logistics.Warehouse ADD CONSTRAINT FK_Warehouse_Manager
    FOREIGN KEY (ManagerId) REFERENCES Logistics.Employee (MemberId);
GO
-- 3.1
ALTER TABLE Catalog.Category ADD CONSTRAINT FK_Category_Parent
    FOREIGN KEY (ParentCategoryId) REFERENCES Catalog.Category (CategoryId);
GO
-- 3.1
ALTER TABLE Catalog.Item ADD CONSTRAINT FK_Item_Seller
    FOREIGN KEY (SellerId) REFERENCES Membership.Member (MemberId);
GO
-- 3.1
ALTER TABLE Catalog.Item ADD CONSTRAINT FK_Item_Inspector
    FOREIGN KEY (InspectorId) REFERENCES Membership.Member (MemberId);
GO
-- 3.1
ALTER TABLE Catalog.Item ADD CONSTRAINT FK_Item_Category
    FOREIGN KEY (CategoryId) REFERENCES Catalog.Category (CategoryId);
GO
-- 3.1
ALTER TABLE Catalog.Item ADD CONSTRAINT FK_Item_Warehouse
    FOREIGN KEY (WarehouseId) REFERENCES Logistics.Warehouse (WarehouseId);
GO
-- 3.1 (the only CASCADE: deleting an item deletes its photos)
ALTER TABLE Catalog.ItemPhoto ADD CONSTRAINT FK_ItemPhoto_Item
    FOREIGN KEY (ItemId) REFERENCES Catalog.Item (ItemId) ON DELETE CASCADE;
GO
-- 3.1
ALTER TABLE Sales.Auction ADD CONSTRAINT FK_Auction_Item
    FOREIGN KEY (ItemId) REFERENCES Catalog.Item (ItemId);
GO
-- 3.1
ALTER TABLE Sales.Bid ADD CONSTRAINT FK_Bid_Auction
    FOREIGN KEY (AuctionId) REFERENCES Sales.Auction (AuctionId);
GO
-- 3.1
ALTER TABLE Sales.Bid ADD CONSTRAINT FK_Bid_Member
    FOREIGN KEY (MemberId) REFERENCES Membership.Member (MemberId);
GO
-- 3.1
ALTER TABLE Sales.AuctionFollower ADD CONSTRAINT FK_AuctionFollower_Auction
    FOREIGN KEY (AuctionId) REFERENCES Sales.Auction (AuctionId);
GO
-- 3.1
ALTER TABLE Sales.AuctionFollower ADD CONSTRAINT FK_AuctionFollower_Member
    FOREIGN KEY (MemberId) REFERENCES Membership.Member (MemberId);
GO

-- 3.2 App language: one statement. NOT NULL + DEFAULT 'ar' fills existing rows with 'ar'.
ALTER TABLE Membership.Member
    ADD AppLanguage CHAR(2) NOT NULL
        CONSTRAINT DF_Member_AppLanguage DEFAULT 'ar'
        CONSTRAINT CK_Member_AppLanguage CHECK (AppLanguage IN ('ar', 'en'));
GO

-- 3.3 Featured items: NOT NULL Yes/No (BIT) with default No (0).
ALTER TABLE Catalog.Item
    ADD IsFeatured BIT NOT NULL
        CONSTRAINT DF_Item_IsFeatured DEFAULT 0;
GO

-- 3.4 Renaming is not ALTER TABLE: use sp_rename.
EXEC sp_rename N'Sales.Bid.IpAddress', N'DeviceIp', N'COLUMN';
GO
-- 3.4 Renaming Capacity directly FAILS:
--   Msg 15336: Object 'Logistics.Warehouse.Capacity' cannot be renamed because the object
--   participates in enforced dependencies.   (the CHECK CK_Warehouse_Capacity is attached to it)
-- So: drop the CHECK, rename the column, re-create the CHECK under the new name (same "> 0" rule).
ALTER TABLE Logistics.Warehouse DROP CONSTRAINT CK_Warehouse_Capacity;
GO
-- 3.4
EXEC sp_rename N'Logistics.Warehouse.Capacity', N'MaxItems', N'COLUMN';
GO
-- 3.4
ALTER TABLE Logistics.Warehouse ADD CONSTRAINT CK_Warehouse_MaxItems
    CHECK (MaxItems > 0);
GO

-- 3.5 Longer names: restate NOT NULL, otherwise the column becomes nullable.
ALTER TABLE Membership.Member ALTER COLUMN FullName NVARCHAR(150) NOT NULL;
GO

-- 3.6 MaxItems <= 30,000 -> smallest type that fits is SMALLINT (TINYINT max 255, SMALLINT max 32,767).
-- First attempt FAILS:
--   ALTER TABLE Logistics.Warehouse ALTER COLUMN MaxItems SMALLINT NOT NULL;
--   Msg 5074: The object 'CK_Warehouse_MaxItems' is dependent on column 'MaxItems'.
--   Msg 4922: ALTER TABLE ALTER COLUMN MaxItems failed because one or more objects access this column.
-- Cause: a CHECK constraint is attached to the column. Fix: drop it, change the type,
-- re-create it keeping "> 0" and adding the new upper limit.
ALTER TABLE Logistics.Warehouse DROP CONSTRAINT CK_Warehouse_MaxItems;
GO
-- 3.6
ALTER TABLE Logistics.Warehouse ALTER COLUMN MaxItems SMALLINT NOT NULL;
GO
-- 3.6
ALTER TABLE Logistics.Warehouse ADD CONSTRAINT CK_Warehouse_MaxItems
    CHECK (MaxItems > 0 AND MaxItems <= 30000);
GO

-- 3.7 New max commission 25 %: a CHECK cannot be edited, so drop and add it again.
-- (Existing categories above 25.00 must be corrected first or the ADD fails.)
ALTER TABLE Catalog.Category DROP CONSTRAINT CK_Category_CommissionPct;
GO
-- 3.7
ALTER TABLE Catalog.Category ADD CONSTRAINT CK_Category_CommissionPct
    CHECK (CommissionPct BETWEEN 0 AND 25);
GO

-- 3.8 Add PendingReview to the allowed statuses and make it the default.
ALTER TABLE Sales.Auction DROP CONSTRAINT CK_Auction_Status;
GO
-- 3.8
ALTER TABLE Sales.Auction DROP CONSTRAINT DF_Auction_Status;
GO
-- 3.8
ALTER TABLE Sales.Auction ADD CONSTRAINT CK_Auction_Status
    CHECK (Status IN ('PendingReview', 'Draft', 'Live', 'Ended', 'Cancelled'));
GO
-- 3.8
ALTER TABLE Sales.Auction ADD CONSTRAINT DF_Auction_Status
    DEFAULT 'PendingReview' FOR Status;
GO

-- 3.9 Optional "Buy Now" price. New nullable column: no existing row can break the rule.
ALTER TABLE Sales.Auction ADD BuyNowPrice DECIMAL(12,2) NULL;
GO
-- 3.9 WITH CHECK (not NOCHECK): the column is brand new, so every existing row is NULL and
-- passes instantly. WITH CHECK keeps the constraint "trusted" so the optimizer can use it;
-- NOCHECK would skip validation and leave it untrusted for no benefit.
ALTER TABLE Sales.Auction WITH CHECK ADD CONSTRAINT CK_Auction_BuyNowPrice
    CHECK (BuyNowPrice IS NULL OR BuyNowPrice > StartingPrice);
GO

-- 3.10 Mobile must be unique. (If it fails, find duplicates first:
--   SELECT Mobile, COUNT(*) FROM Membership.Member GROUP BY Mobile HAVING COUNT(*) > 1;)
ALTER TABLE Membership.Member ADD CONSTRAINT UQ_Member_Mobile UNIQUE (Mobile);
GO

-- 3.11 Replace IsVerified (Yes/No) by VerifiedAt (when).
ALTER TABLE Membership.Member ADD VerifiedAt DATETIME2(3) NULL;
GO
-- 3.11 Keep the old information: verified members get a best-effort timestamp
-- (the real verification time was never recorded, so registration time is used).
UPDATE Membership.Member SET VerifiedAt = RegisteredAt WHERE IsVerified = 1;
GO
-- 3.11 First attempt FAILS:
--   ALTER TABLE Membership.Member DROP COLUMN IsVerified;
--   Msg 5074: The object 'DF_Member_IsVerified' is dependent on column 'IsVerified'.
--   Msg 4922: ALTER TABLE DROP COLUMN IsVerified failed because one or more objects access this column.
-- Cause: the DEFAULT constraint is attached to the column. Fix: drop it first.
ALTER TABLE Membership.Member DROP CONSTRAINT DF_Member_IsVerified;
GO
-- 3.11
ALTER TABLE Membership.Member DROP COLUMN IsVerified;
GO

-- 3.12 New schema owned by marketing; move the "followed auctions" table into it.
CREATE SCHEMA Marketing;
GO
-- 3.12
ALTER SCHEMA Marketing TRANSFER Sales.AuctionFollower;
GO

/* Sanity check (optional): no table may be in dbo.
SELECT s.name AS SchemaName, t.name AS TableName
FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
ORDER BY s.name, t.name;
*/
