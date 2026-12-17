USE PortfolioProjectsDB;
GO

-- Step 1: Ensure Orders has all columns needed for Project 11
IF COL_LENGTH('dbo.Orders', 'PromoCode') IS NULL
    ALTER TABLE dbo.Orders ADD PromoCode VARCHAR(30) NULL;
IF COL_LENGTH('dbo.Orders', 'DeviceFingerprint') IS NULL
    ALTER TABLE dbo.Orders ADD DeviceFingerprint VARCHAR(80) NULL;
IF COL_LENGTH('dbo.Orders', 'ShippingAddressLine1') IS NULL
    ALTER TABLE dbo.Orders ADD ShippingAddressLine1 NVARCHAR(150) NULL;
IF COL_LENGTH('dbo.Orders', 'PostalCode') IS NULL
    ALTER TABLE dbo.Orders ADD PostalCode VARCHAR(20) NULL;
IF COL_LENGTH('dbo.Orders', 'NetAmount') IS NULL
    ALTER TABLE dbo.Orders ADD NetAmount DECIMAL(14,2) NOT NULL CONSTRAINT DF_Orders_NetAmount DEFAULT (0);
IF COL_LENGTH('dbo.Orders', 'OrderDate') IS NULL
    ALTER TABLE dbo.Orders ADD OrderDate DATETIME2 NOT NULL CONSTRAINT DF_Orders_OrderDate DEFAULT (SYSUTCDATETIME());
GO

-- Step 2: Ensure Customers has CreatedAt
IF COL_LENGTH('dbo.Customers', 'CreatedAt') IS NULL
    ALTER TABLE dbo.Customers ADD CreatedAt DATETIME2 NOT NULL CONSTRAINT DF_Customers_CreatedAt DEFAULT (SYSUTCDATETIME());
GO

-- Step 3: Populate sample fraud/collusion test rows if not already present
IF NOT EXISTS (SELECT 1 FROM dbo.Orders WHERE PromoCode = 'FLASH50' AND DeviceFingerprint = 'DEV-FRAUD-9')
BEGIN
    INSERT INTO dbo.Orders (
        CustomerID, OrderDate, SettledDate, OrderStatus,
        CurrencyCode, OrderTotalLocal, NetAmount, PromoCode,
        DeviceFingerprint, ShippingAddressLine1, PostalCode
    )
    SELECT TOP 2
        c.CustomerID,
        DATEADD(HOUR, -6, SYSUTCDATETIME()),
        NULL,
        'Paid',
        'USD',
        250.00,
        250.00,
        'FLASH50',
        'DEV-FRAUD-9',
        '21 Hazratganj Marg',
        '226001'
    FROM dbo.Customers AS c
    ORDER BY c.CustomerID DESC;
END
GO

-- Step 4: Revised Project 11 Query - Promo Collusion & Fraud Risk Scoring
WITH OrderSignals AS (
    SELECT
        o.OrderID,
        o.CustomerID,
        c.FullName AS CustomerName,
        c.Email AS CustomerEmail,
        c.Phone AS CustomerPhone,
        c.City AS CustomerCity,
        c.CreatedAt AS AccountCreatedAt,
        o.OrderDate,
        o.PromoCode,
        o.DeviceFingerprint,
        ISNULL(LOWER(LTRIM(RTRIM(o.ShippingAddressLine1))), '') + '|' + ISNULL(o.PostalCode, '') AS NormalizedAddress,
        o.NetAmount,
        COUNT(*) OVER (PARTITION BY o.DeviceFingerprint, o.PromoCode) AS SameDevicePromoCount,
        COUNT(*) OVER (
            PARTITION BY ISNULL(LOWER(LTRIM(RTRIM(o.ShippingAddressLine1))), '') + '|' + ISNULL(o.PostalCode, ''),
                         o.PromoCode
        ) AS SameAddrPromoCount
    FROM dbo.Orders AS o
    INNER JOIN dbo.Customers AS c
        ON o.CustomerID = c.CustomerID
    WHERE o.PromoCode IS NOT NULL
      AND o.OrderDate >= DATEADD(DAY, -30, SYSUTCDATETIME())
)
SELECT
    OrderID,
    CustomerID,
    CustomerName,
    CustomerEmail,
    CustomerPhone,
    CustomerCity,
    PromoCode,
    DeviceFingerprint,
    NormalizedAddress,
    OrderDate,
    NetAmount,
    SameDevicePromoCount,
    SameAddrPromoCount,
    DATEDIFF(HOUR, AccountCreatedAt, OrderDate) AS AccountAgeHoursAtOrder,
    (CASE WHEN SameDevicePromoCount >= 2 THEN 40 ELSE 0 END)
    + (CASE WHEN SameAddrPromoCount >= 2 THEN 35 ELSE 0 END)
    + (CASE WHEN DATEDIFF(HOUR, AccountCreatedAt, OrderDate) <= 72 THEN 25 ELSE 0 END) AS FraudRiskScore,
    CASE
        WHEN (
            (CASE WHEN SameDevicePromoCount >= 2 THEN 40 ELSE 0 END)
            + (CASE WHEN SameAddrPromoCount >= 2 THEN 35 ELSE 0 END)
            + (CASE WHEN DATEDIFF(HOUR, AccountCreatedAt, OrderDate) <= 72 THEN 25 ELSE 0 END)
        ) >= 60 THEN 'High Risk - Manual Review'
        ELSE 'Moderate / Watchlist'
    END AS RiskTier
FROM OrderSignals
WHERE SameDevicePromoCount >= 2 OR SameAddrPromoCount >= 2
ORDER BY FraudRiskScore DESC, OrderDate DESC;
GO