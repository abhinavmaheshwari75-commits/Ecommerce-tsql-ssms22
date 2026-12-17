USE PortfolioProjectsDB;
GO

-- Step 1: Create OrderReturns table if it does not already exist
IF OBJECT_ID('dbo.OrderReturns', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.OrderReturns (
        ReturnID INT IDENTITY(1,1) PRIMARY KEY,
        OrderItemID INT NOT NULL FOREIGN KEY REFERENCES dbo.OrderItems(OrderItemID),
        ReturnReason NVARCHAR(100) NOT NULL,
        ReturnStatus VARCHAR(30) NOT NULL DEFAULT 'Approved',
        RefundAmount DECIMAL(12,2) NOT NULL DEFAULT 0,
        ReturnShippingCost DECIMAL(12,2) NOT NULL DEFAULT 0,
        ReturnedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
    );
END
GO

-- Step 2: Insert sample approved returns across existing OrderItems
INSERT INTO dbo.OrderReturns (OrderItemID, ReturnReason, ReturnStatus, RefundAmount, ReturnShippingCost, ReturnedAt)
SELECT v.OrderItemID, v.ReturnReason, v.ReturnStatus, v.RefundAmount, v.ReturnShippingCost, v.ReturnedAt
FROM (VALUES
    (1, 'DamagedInTransit', 'Approved', 899.00, 18.00, DATEADD(DAY, -3, GETDATE())),
    (3, 'WrongItemSent',   'Approved', 389.00, 12.00, DATEADD(DAY, -7, GETDATE())),
    (6, 'NotAsDescribed',  'Approved', 95.00,  10.00, DATEADD(DAY, -12, GETDATE())),
    (7, 'SizeOrFitIssue',  'Approved', 35.00,  8.00,  DATEADD(DAY, -15, GETDATE()))
) AS v(OrderItemID, ReturnReason, ReturnStatus, RefundAmount, ReturnShippingCost, ReturnedAt)
WHERE EXISTS (SELECT 1 FROM dbo.OrderItems AS oi WHERE oi.OrderItemID = v.OrderItemID)
  AND NOT EXISTS (
      SELECT 1
      FROM dbo.OrderReturns AS r
      WHERE r.OrderItemID = v.OrderItemID
        AND r.ReturnReason = v.ReturnReason
  );
GO

-- Step 3: Revised Project 9 Query - Return Reason Pareto & Defect Loss Analysis
WITH ReturnLossByReason AS (
    SELECT
        ISNULL(r.ReturnReason, 'Unspecified') AS ReturnReason,
        ISNULL(p.CategoryName, 'Uncategorized') AS CategoryName,
        p.SKU,
        p.ProductName,
        COUNT(r.ReturnID) AS ReturnCount,
        SUM(CAST(r.RefundAmount + ISNULL(r.ReturnShippingCost, 0) AS DECIMAL(14, 2))) AS TotalReturnCost
    FROM dbo.OrderReturns AS r
    INNER JOIN dbo.OrderItems AS oi
        ON r.OrderItemID = oi.OrderItemID
    INNER JOIN dbo.Products AS p
        ON oi.ProductID = p.ProductID
    WHERE r.ReturnStatus = 'Approved'
    GROUP BY
        ISNULL(r.ReturnReason, 'Unspecified'),
        ISNULL(p.CategoryName, 'Uncategorized'),
        p.SKU,
        p.ProductName
),
ParetoCalc AS (
    SELECT
        ReturnReason,
        CategoryName,
        SKU,
        ProductName,
        ReturnCount,
        TotalReturnCost,
        SUM(TotalReturnCost) OVER () AS GrandTotalCost,
        SUM(TotalReturnCost) OVER (
            ORDER BY TotalReturnCost DESC, ReturnReason ASC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS CumulativeCost
    FROM ReturnLossByReason
)
SELECT
    ReturnReason,
    CategoryName,
    SKU,
    ProductName,
    ReturnCount,
    TotalReturnCost,
    CAST(TotalReturnCost * 100.0 / NULLIF(GrandTotalCost, 0) AS DECIMAL(6, 2)) AS ShareOfLossPct,
    CAST(CumulativeCost * 100.0 / NULLIF(GrandTotalCost, 0) AS DECIMAL(6, 2)) AS CumulativeLossPct,
    CASE
        WHEN (CumulativeCost * 100.0 / NULLIF(GrandTotalCost, 0)) <= 80.0 THEN 'Vital Few (Action Priority)'
        ELSE 'Trivial Many'
    END AS ParetoTier
FROM ParetoCalc
ORDER BY TotalReturnCost DESC, ReturnReason ASC;
GO