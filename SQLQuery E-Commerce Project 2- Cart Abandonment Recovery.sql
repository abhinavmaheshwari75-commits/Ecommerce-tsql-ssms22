WITH AbandonedCarts AS (
    SELECT
        sc.CartID,
        sc.CustomerID,
        c.FullName,
        c.Email,
        c.Phone,
        sc.LastUpdatedAt AS AbandonedAt,
        SUM(CAST(sci.Quantity AS DECIMAL(18, 2)) * p.UnitPrice) AS CartValue,
        SUM(sci.Quantity) AS TotalItems
    FROM ShoppingCarts AS sc
    INNER JOIN Customers AS c
        ON sc.CustomerID = c.CustomerID
    INNER JOIN ShoppingCartItems AS sci
        ON sc.CartID = sci.CartID
    INNER JOIN Products AS p
        ON sci.ProductID = p.ProductID
    WHERE sc.CartStatus = 'Abandoned'
      AND sc.LastUpdatedAt >= DATEADD(DAY, -90, GETDATE())
    GROUP BY
        sc.CartID,
        sc.CustomerID,
        c.FullName,
        c.Email,
        c.Phone,
        sc.LastUpdatedAt
    HAVING SUM(sci.Quantity) > 0
),
RecoveredOrders AS (
    SELECT
        ac.CartID,
        ac.CustomerID,
        ac.FullName,
        ac.Email,
        ac.Phone,
        ac.AbandonedAt,
        ac.CartValue,
        ac.TotalItems,
        MIN(o.OrderID) AS FirstRecoveredOrderID,
        MIN(o.OrderDate) AS RecoveredAt,
        MAX(o.NetAmount) AS RecoveredRevenue
    FROM AbandonedCarts AS ac
    LEFT JOIN Orders AS o
        ON ac.CustomerID = o.CustomerID
       AND o.OrderStatus IN ('Paid', 'Packed', 'Shipped', 'Delivered')
       AND o.OrderDate > ac.AbandonedAt
       AND o.OrderDate <= DATEADD(HOUR, 72, ac.AbandonedAt)
    GROUP BY
        ac.CartID,
        ac.CustomerID,
        ac.FullName,
        ac.Email,
        ac.Phone,
        ac.AbandonedAt,
        ac.CartValue,
        ac.TotalItems
)
SELECT
    CartID,
    FullName,
    Email,
    Phone,
    AbandonedAt,
    CartValue,
    FirstRecoveredOrderID,
    ISNULL(RecoveredRevenue, 0) AS RecoveredRevenue,
    CASE
        WHEN FirstRecoveredOrderID IS NOT NULL THEN 'Recovered Within 72h'
        ELSE 'Still Abandoned (Follow Up)'
    END AS RecoveryStatus
FROM RecoveredOrders
ORDER BY AbandonedAt DESC;
GO