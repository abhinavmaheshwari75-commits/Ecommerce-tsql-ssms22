WITH FirstPurchase AS (
    SELECT
        CustomerID,
        DATEFROMPARTS(YEAR(MIN(OrderDate)), MONTH(MIN(OrderDate)), 1) AS CohortMonth
    FROM Orders
    WHERE OrderStatus IN ('Paid', 'Packed', 'Shipped', 'Delivered')
    GROUP BY CustomerID
),
CohortOrders AS (
    SELECT
        fp.CohortMonth,
        DATEDIFF(MONTH, fp.CohortMonth, DATEFROMPARTS(YEAR(o.OrderDate), MONTH(o.OrderDate), 1)) AS MonthsSinceAcquisition,
        o.CustomerID,
        o.NetAmount
    FROM FirstPurchase fp
    INNER JOIN Orders o
        ON fp.CustomerID = o.CustomerID
    WHERE o.OrderStatus IN ('Paid', 'Packed', 'Shipped', 'Delivered')
),
CohortSize AS (
    SELECT CohortMonth, COUNT(DISTINCT CustomerID) AS InitialCustomers
    FROM CohortOrders
    WHERE MonthsSinceAcquisition = 0
    GROUP BY CohortMonth
)
SELECT
    co.CohortMonth,
    cs.InitialCustomers,
    co.MonthsSinceAcquisition,
    COUNT(DISTINCT co.CustomerID) AS RetainedCustomers,
    CAST(COUNT(DISTINCT co.CustomerID) * 100.0 / NULLIF(cs.InitialCustomers, 0) AS DECIMAL(6,2)) AS RetentionPct,
    SUM(co.NetAmount) AS CohortPeriodRevenue,
    SUM(SUM(co.NetAmount)) OVER (PARTITION BY co.CohortMonth ORDER BY co.MonthsSinceAcquisition) AS CumulativeCohortRevenue
FROM CohortOrders co
INNER JOIN CohortSize cs ON co.CohortMonth = cs.CohortMonth
WHERE co.MonthsSinceAcquisition >= 0
GROUP BY co.CohortMonth, cs.InitialCustomers, co.MonthsSinceAcquisition
ORDER BY co.CohortMonth DESC, co.MonthsSinceAcquisition ASC;