USE PortfolioProjectsDB;
GO

WITH CustomerEconomics AS (
    SELECT
        c.CustomerID,
        c.FullName,
        c.Email,
        c.City,
        ISNULL(c.AcquisitionChannel, 'Unknown') AS AcquisitionChannel,
        CAST(ISNULL(c.AcquisitionCost, 0) AS DECIMAL(12, 2)) AS CAC,
        MIN(o.OrderDate) AS FirstOrderDate,
        COUNT(DISTINCT o.OrderID) AS TotalOrders,
        SUM(CAST(oi.Quantity AS DECIMAL(14, 2)) * (oi.UnitPrice - p.UnitCost)) AS CumulativeGrossMargin,
        SUM(CAST(o.NetAmount AS DECIMAL(14, 2))) AS TotalRevenue
    FROM dbo.Customers AS c
    INNER JOIN dbo.Orders AS o ON c.CustomerID = o.CustomerID
    INNER JOIN dbo.OrderItems AS oi ON o.OrderID = oi.OrderID
    INNER JOIN dbo.Products AS p ON oi.ProductID = p.ProductID
    WHERE o.OrderStatus IN ('Paid', 'Packed', 'Shipped', 'Delivered')
    GROUP BY c.CustomerID, c.FullName, c.Email, c.City, c.AcquisitionChannel, c.AcquisitionCost
),
CLVCalc AS (
    SELECT
        *,
        CAST(CumulativeGrossMargin / NULLIF(DATEDIFF(MONTH, FirstOrderDate, SYSUTCDATETIME()) + 1, 0) AS DECIMAL(14, 2)) AS AvgMonthlyMargin
    FROM CustomerEconomics
)
SELECT
    CustomerID,
    FullName,
    Email,
    City,
    AcquisitionChannel,
    CAC,
    TotalOrders,
    TotalRevenue,
    CAST(CumulativeGrossMargin AS DECIMAL(14, 2)) AS CumulativeGrossMargin,
    CAST(AvgMonthlyMargin * 24 AS DECIMAL(14, 2)) AS Projected24MoMarginCLV,
    CASE
        WHEN AvgMonthlyMargin > 0 THEN CAST(CAC / AvgMonthlyMargin AS DECIMAL(6, 1))
        ELSE NULL
    END AS EstimatedPaybackMonths
FROM CLVCalc
ORDER BY Projected24MoMarginCLV DESC;
GO