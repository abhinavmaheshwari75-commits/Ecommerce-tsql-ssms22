USE PortfolioProjectsDB;
GO

-- Step 1: Turn off system versioning if it was ever partially enabled (safe guard)
IF OBJECTPROPERTY(OBJECT_ID('dbo.Products'), 'TableTemporalType') = 2
BEGIN
    ALTER TABLE dbo.Products SET (SYSTEM_VERSIONING = OFF);
END
GO

-- Step 2: Add required generated period columns and enable temporal versioning
ALTER TABLE dbo.Products
ADD
    SysStartTime DATETIME2 GENERATED ALWAYS AS ROW START HIDDEN
        CONSTRAINT DF_Products_SysStart DEFAULT SYSUTCDATETIME(),
    SysEndTime DATETIME2 GENERATED ALWAYS AS ROW END HIDDEN
        CONSTRAINT DF_Products_SysEnd DEFAULT CONVERT(DATETIME2, '9999-12-31 23:59:59.9999999'),
    PERIOD FOR SYSTEM_TIME (SysStartTime, SysEndTime);
GO

ALTER TABLE dbo.Products
SET (
    SYSTEM_VERSIONING = ON (
        HISTORY_TABLE = dbo.ProductsHistory,
        DATA_CONSISTENCY_CHECK = ON
    )
);
GO

-- Step 3: Simulate a price increase (> 20%) so historical rows exist in ProductsHistory
UPDATE dbo.Products
SET UnitPrice = 1150.00,
    ModifiedAt = SYSUTCDATETIME()
WHERE SKU = 'SKU-101';
GO

-- Step 4: Revised Project 7 Query - Price History & Margin Erosion via Temporal Table
WITH TemporalPriceSnapshots AS (
    SELECT
        ProductID,
        SKU,
        ProductName,
        UnitCost,
        UnitPrice,
        CAST((UnitPrice - UnitCost) * 100.0 / NULLIF(UnitPrice, 0) AS DECIMAL(6, 2)) AS MarginPct,
        SysStartTime,
        SysEndTime,
        ROW_NUMBER() OVER (PARTITION BY ProductID ORDER BY SysStartTime DESC) AS VersionRankDesc
    FROM dbo.Products FOR SYSTEM_TIME ALL
    WHERE UnitPrice > 0
),
CurrentVsPrevious AS (
    SELECT
        curr.ProductID,
        curr.SKU,
        curr.ProductName,
        curr.UnitCost,
        prev.UnitPrice AS PreviousPrice,
        curr.UnitPrice AS CurrentPrice,
        prev.MarginPct AS PreviousMarginPct,
        curr.MarginPct AS CurrentMarginPct,
        curr.SysStartTime AS PriceChangedAt
    FROM TemporalPriceSnapshots AS curr
    INNER JOIN TemporalPriceSnapshots AS prev
        ON curr.ProductID = prev.ProductID
       AND curr.VersionRankDesc = 1
       AND prev.VersionRankDesc = 2
)
SELECT
    ProductID,
    SKU,
    ProductName,
    UnitCost,
    PreviousPrice,
    CurrentPrice,
    CAST((CurrentPrice - PreviousPrice) * 100.0 / NULLIF(PreviousPrice, 0) AS DECIMAL(6, 2)) AS PriceChangePct,
    PreviousMarginPct,
    CurrentMarginPct,
    CAST(CurrentMarginPct - PreviousMarginPct AS DECIMAL(6, 2)) AS MarginChangePts,
    PriceChangedAt
FROM CurrentVsPrevious
WHERE PreviousPrice > 0
ORDER BY PriceChangePct DESC;
GO