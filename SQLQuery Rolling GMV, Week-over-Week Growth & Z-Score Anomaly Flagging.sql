USE PortfolioProjectsDB;
GO

WITH DailySales AS (
    SELECT
        CAST(OrderDate AS DATE) AS BusinessDate,
        COUNT(DISTINCT OrderID) AS OrderCount,
        SUM(CAST(NetAmount AS DECIMAL(14, 2))) AS DailyGMV
    FROM dbo.Orders
    WHERE OrderStatus IN ('Paid', 'Packed', 'Shipped', 'Delivered')
      AND OrderDate >= DATEADD(DAY, -120, SYSUTCDATETIME())
    GROUP BY CAST(OrderDate AS DATE)
),
RollingMetrics AS (
    SELECT
        BusinessDate,
        OrderCount,
        DailyGMV,
        LAG(DailyGMV, 7) OVER (ORDER BY BusinessDate) AS GMV_7DaysAgo,
        AVG(DailyGMV) OVER (ORDER BY BusinessDate ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS Rolling7DayGMVAvg,
        AVG(DailyGMV) OVER (ORDER BY BusinessDate ROWS BETWEEN 29 PRECEDING AND CURRENT ROW) AS Rolling30DayGMVAvg,
        STDEV(DailyGMV) OVER (ORDER BY BusinessDate ROWS BETWEEN 29 PRECEDING AND CURRENT ROW) AS Rolling30DayGMVStdDev
    FROM DailySales
)
SELECT
    BusinessDate,
    OrderCount,
    DailyGMV,
    CAST(Rolling7DayGMVAvg AS DECIMAL(14, 2)) AS Rolling7DayAvg,
    CAST((DailyGMV - GMV_7DaysAgo) * 100.0 / NULLIF(GMV_7DaysAgo, 0) AS DECIMAL(6, 2)) AS WoWGrowthPct,
    CAST((DailyGMV - Rolling30DayGMVAvg) / NULLIF(Rolling30DayGMVStdDev, 0) AS DECIMAL(5, 2)) AS ZScore30D
FROM RollingMetrics
ORDER BY BusinessDate DESC;
GO