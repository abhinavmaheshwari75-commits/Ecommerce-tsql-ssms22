USE PortfolioProjectsDB;
GO

WITH Touchpoints AS (
    SELECT
        mt.CustomerID,
        mt.OrderID,
        mt.Channel,
        mt.EventTimestamp,
        ROW_NUMBER() OVER (PARTITION BY mt.OrderID ORDER BY mt.EventTimestamp ASC) AS TouchAsc,
        ROW_NUMBER() OVER (PARTITION BY mt.OrderID ORDER BY mt.EventTimestamp DESC) AS TouchDesc,
        COUNT(*) OVER (PARTITION BY mt.OrderID) AS TotalTouches
    FROM dbo.MarketingTouchpoints AS mt
),
AttributedTouches AS (
    SELECT
        t.OrderID,
        t.Channel,
        o.NetAmount,
        CASE
            WHEN t.TotalTouches = 1 THEN 1.0
            WHEN t.TouchAsc = 1 THEN 0.40
            WHEN t.TouchDesc = 1 THEN 0.40
            ELSE 0.20 / NULLIF(t.TotalTouches - 2, 0)
        END AS PositionWeight,
        CASE WHEN t.TouchDesc = 1 THEN 1.0 ELSE 0.0 END AS LastClickWeight
    FROM Touchpoints AS t
    INNER JOIN dbo.Orders AS o ON t.OrderID = o.OrderID
    WHERE o.OrderStatus IN ('Paid', 'Packed', 'Shipped', 'Delivered')
)
SELECT
    Channel,
    COUNT(DISTINCT OrderID) AS AssistedOrders,
    CAST(SUM(NetAmount * LastClickWeight) AS DECIMAL(14, 2)) AS LastClickRevenue,
    CAST(SUM(NetAmount * PositionWeight) AS DECIMAL(14, 2)) AS PositionBasedRevenue
FROM AttributedTouches
GROUP BY Channel
ORDER BY PositionBasedRevenue DESC;
GO