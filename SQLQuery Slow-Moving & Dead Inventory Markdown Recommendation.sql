USE PortfolioProjectsDB;
GO

WITH Sales30D AS (
    SELECT
        oi.ProductID,
        SUM(oi.Quantity) AS UnitsSold30D
    FROM dbo.OrderItems AS oi
    INNER JOIN dbo.Orders AS o ON oi.OrderID = o.OrderID
    WHERE o.OrderDate >= DATEADD(DAY, -30, SYSUTCDATETIME())
      AND o.OrderStatus <> 'Cancelled'
    GROUP BY oi.ProductID
),
InventoryCalc AS (
    SELECT
        p.ProductID,
        p.SKU,
        p.ProductName,
        p.CategoryName,
        p.CurrentStock,
        p.UnitCost,
        CAST(p.CurrentStock * p.UnitCost AS DECIMAL(14, 2)) AS TiedCapital,
        ISNULL(s.UnitsSold30D, 0) AS UnitsSold30D,
        CASE
            WHEN ISNULL(s.UnitsSold30D, 0) = 0 THEN 9999
            ELSE CAST((p.CurrentStock / NULLIF(s.UnitsSold30D / 30.0, 0)) AS INT)
        END AS EstimatedDaysOfSupply
    FROM dbo.Products AS p
    LEFT JOIN Sales30D AS s ON p.ProductID = s.ProductID
    WHERE p.CurrentStock > 0
)
SELECT
    ProductID,
    SKU,
    ProductName,
    CategoryName,
    CurrentStock,
    UnitCost,
    TiedCapital,
    UnitsSold30D,
    EstimatedDaysOfSupply,
    CASE
        WHEN UnitsSold30D = 0 THEN '35% Clearance Markdown'
        WHEN EstimatedDaysOfSupply > 180 THEN '25% Promo Markdown'
        WHEN EstimatedDaysOfSupply > 120 THEN '15% Bundle / Flash Deal'
        ELSE 'No Markdown Needed'
    END AS RecommendedAction
FROM InventoryCalc
ORDER BY TiedCapital DESC;
GO