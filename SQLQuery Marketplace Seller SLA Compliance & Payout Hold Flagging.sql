USE PortfolioProjectsDB;
GO

-- Step 1: Create Sellers table if missing
IF OBJECT_ID('dbo.Sellers', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Sellers (
        SellerID INT IDENTITY(1,1) PRIMARY KEY,
        StoreName NVARCHAR(120) NOT NULL,
        ContactName NVARCHAR(100) NOT NULL,
        ContactEmail NVARCHAR(150) NOT NULL,
        Phone NVARCHAR(25) NULL,
        City NVARCHAR(60) NULL,
        OnboardingDate DATE NOT NULL DEFAULT CAST(SYSUTCDATETIME() AS DATE)
    );
END
GO

-- Step 2: Ensure OrderItems has SellerID, ShipByDeadline, and ShippedAt columns
IF COL_LENGTH('dbo.OrderItems', 'SellerID') IS NULL
    ALTER TABLE dbo.OrderItems ADD SellerID INT NULL;
IF COL_LENGTH('dbo.OrderItems', 'ShipByDeadline') IS NULL
    ALTER TABLE dbo.OrderItems ADD ShipByDeadline DATETIME2 NULL;
IF COL_LENGTH('dbo.OrderItems', 'ShippedAt') IS NULL
    ALTER TABLE dbo.OrderItems ADD ShippedAt DATETIME2 NULL;
GO

-- Step 3: Insert sample marketplace sellers
INSERT INTO dbo.Sellers (StoreName, ContactName, ContactEmail, Phone, City, OnboardingDate)
SELECT v.StoreName, v.ContactName, v.ContactEmail, v.Phone, v.City, v.OnboardingDate
FROM (VALUES
    ('Apex Digital Hub', 'Raghav Mehta', 'raghav@apexdigital.example.com', '+91-9833003301', 'Mumbai', '2025-01-15'),
    ('GearCraft Accessories', 'Neha Kapoor', 'neha@gearcraft.example.com', '+91-9833003302', 'Delhi', '2025-03-10')
) AS v(StoreName, ContactName, ContactEmail, Phone, City, OnboardingDate)
WHERE NOT EXISTS (
    SELECT 1 FROM dbo.Sellers AS s WHERE s.StoreName = v.StoreName
);
GO

-- Step 4: Link sample OrderItems to sellers and shipping timestamps
UPDATE oi
SET
    SellerID = CASE WHEN oi.OrderItemID % 2 = 1 THEN 1 ELSE 2 END,
    ShipByDeadline = DATEADD(HOUR, 24, o.OrderDate),
    ShippedAt = CASE
        WHEN oi.OrderItemID % 3 = 0 THEN DATEADD(HOUR, 36, o.OrderDate) -- Late shipment
        ELSE DATEADD(HOUR, 14, o.OrderDate) -- On-time shipment
    END
FROM dbo.OrderItems AS oi
INNER JOIN dbo.Orders AS o ON oi.OrderID = o.OrderID
WHERE oi.SellerID IS NULL;
GO

-- Step 5: Revised Project 13 Query - Marketplace Seller SLA & Payout Hold Status
WITH SellerPerf AS (
    SELECT
        s.SellerID,
        s.StoreName,
        s.ContactName,
        s.ContactEmail,
        s.Phone,
        s.City,
        COUNT(oi.OrderItemID) AS TotalLineItems,
        SUM(CASE WHEN oi.ItemStatus = 'CancelledBySeller' THEN 1 ELSE 0 END) AS SellerCancelledItems,
        SUM(
            CASE
                WHEN oi.ShippedAt IS NOT NULL
                 AND oi.ShipByDeadline IS NOT NULL
                 AND oi.ShippedAt > oi.ShipByDeadline
                THEN 1 ELSE 0
            END
        ) AS LateShipments,
        SUM(
            CASE
                WHEN r.ReturnID IS NOT NULL
                 AND r.ReturnReason IN ('DamagedInTransit', 'WrongItemSent', 'NotAsDescribed')
                THEN 1 ELSE 0
            END
        ) AS DefectReturns
    FROM dbo.Sellers AS s
    INNER JOIN dbo.OrderItems AS oi ON s.SellerID = oi.SellerID
    INNER JOIN dbo.Orders AS o ON oi.OrderID = o.OrderID
    LEFT JOIN dbo.OrderReturns AS r ON oi.OrderItemID = r.OrderItemID
    WHERE o.OrderDate >= DATEADD(DAY, -60, SYSUTCDATETIME())
    GROUP BY
        s.SellerID,
        s.StoreName,
        s.ContactName,
        s.ContactEmail,
        s.Phone,
        s.City
)
SELECT
    SellerID,
    StoreName,
    ContactName,
    ContactEmail,
    Phone,
    City,
    TotalLineItems,
    CAST(SellerCancelledItems * 100.0 / NULLIF(TotalLineItems, 0) AS DECIMAL(5, 2)) AS CancellationRatePct,
    CAST(LateShipments * 100.0 / NULLIF(TotalLineItems, 0) AS DECIMAL(5, 2)) AS LateShipmentRatePct,
    CAST(DefectReturns * 100.0 / NULLIF(TotalLineItems, 0) AS DECIMAL(5, 2)) AS DefectRatePct,
    CASE
        WHEN (SellerCancelledItems * 100.0 / NULLIF(TotalLineItems, 0)) > 5.0
          OR (LateShipments * 100.0 / NULLIF(TotalLineItems, 0)) > 8.0
          OR (DefectReturns * 100.0 / NULLIF(TotalLineItems, 0)) > 6.0
        THEN 'HOLD PAYOUT - SLA BREACH'
        ELSE 'CLEARED FOR PAYOUT'
    END AS PayoutStatus
FROM SellerPerf
WHERE TotalLineItems >= 1
ORDER BY PayoutStatus DESC, LateShipmentRatePct DESC;
GO