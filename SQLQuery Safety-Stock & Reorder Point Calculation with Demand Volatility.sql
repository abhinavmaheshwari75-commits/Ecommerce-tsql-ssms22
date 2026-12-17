WITH DailyDemand AS (
    SELECT
        p.ProductID,
        p.SKU,
        p.ProductName,
        p.LeadTimeDays,
        p.CurrentStock,
        CAST(o.OrderDate AS DATE) AS SalesDay,
        SUM(oi.Quantity) AS UnitsSold
    FROM Products p
    LEFT JOIN OrderItems oi ON p.ProductID = oi.ProductID
    LEFT JOIN Orders o
        ON oi.OrderID = o.OrderID
       AND o.OrderDate >= DATEADD(DAY, -30, CAST(GETDATE() AS DATE))
       AND o.OrderStatus <> 'Cancelled'
    WHERE p.IsActive = 1
    GROUP BY p.ProductID, p.SKU, p.ProductName, p.LeadTimeDays, p.CurrentStock, CAST(o.OrderDate AS DATE)
),
DemandStats AS (
    SELECT
        ProductID,
        SKU,
        ProductName,
        LeadTimeDays,
        CurrentStock,
        ISNULL(AVG(CAST(UnitsSold AS FLOAT)), 0.0) AS AvgDailyDemand,
        ISNULL(STDEV(CAST(UnitsSold AS FLOAT)), 0.0) AS StdDevDailyDemand
    FROM DailyDemand
    GROUP BY ProductID, SKU, ProductName, LeadTimeDays, CurrentStock
)
SELECT
    ProductID,
    SKU,
    ProductName,
    CurrentStock,
    LeadTimeDays,
    CAST(AvgDailyDemand AS DECIMAL(10,2)) AS AvgDailyDemand,
    CAST(1.65 * StdDevDailyDemand * SQRT(CAST(LeadTimeDays AS FLOAT)) AS INT) AS SafetyStockUnits,
    CAST((AvgDailyDemand * LeadTimeDays) + (1.65 * StdDevDailyDemand * SQRT(CAST(LeadTimeDays AS FLOAT))) AS INT) AS ReorderPointUnits,
    CASE
        WHEN CurrentStock <= (AvgDailyDemand * LeadTimeDays) THEN 'CRITICAL - Stockout Imminent'
        WHEN CurrentStock <= (AvgDailyDemand * LeadTimeDays) + (1.65 * StdDevDailyDemand * SQRT(CAST(LeadTimeDays AS FLOAT))) THEN 'REORDER NOW'
        ELSE 'HEALTHY'
    END AS ReplenishmentStatus
FROM DemandStats
ORDER BY ReplenishmentStatus ASC, CurrentStock ASC;