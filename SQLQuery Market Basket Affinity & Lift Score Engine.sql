DECLARE @TotalOrders FLOAT = (SELECT COUNT(DISTINCT OrderID) FROM Orders WHERE OrderStatus <> 'Cancelled');

WITH OrderProducts AS (
    SELECT DISTINCT oi.OrderID, oi.ProductID
    FROM OrderItems oi
    INNER JOIN Orders o ON oi.OrderID = o.OrderID
    WHERE o.OrderStatus <> 'Cancelled'
),
SingleCounts AS (
    SELECT ProductID, COUNT(DISTINCT OrderID) AS ProdOrders
    FROM OrderProducts
    GROUP BY ProductID
),
PairCounts AS (
    SELECT
        a.ProductID AS ProductA,
        b.ProductID AS ProductB,
        COUNT(*) AS CoOccurrenceOrders
    FROM OrderProducts a
    INNER JOIN OrderProducts b
        ON a.OrderID = b.OrderID
       AND a.ProductID < b.ProductID
    GROUP BY a.ProductID, b.ProductID
    HAVING COUNT(*) >= 10
)
SELECT TOP 25
    pa.ProductName AS ItemA,
    pb.ProductName AS ItemB,
    pc.CoOccurrenceOrders,
    CAST((pc.CoOccurrenceOrders / @TotalOrders) * 100.0 AS DECIMAL(6,3)) AS SupportPct,
    CAST(
        (pc.CoOccurrenceOrders / @TotalOrders)
        / NULLIF(((sa.ProdOrders / @TotalOrders) * (sb.ProdOrders / @TotalOrders)), 0)
        AS DECIMAL(8,3)
    ) AS LiftScore
FROM PairCounts pc
INNER JOIN SingleCounts sa ON pc.ProductA = sa.ProductID
INNER JOIN SingleCounts sb ON pc.ProductB = sb.ProductID
INNER JOIN Products pa ON pc.ProductA = pa.ProductID
INNER JOIN Products pb ON pc.ProductB = pb.ProductID
ORDER BY LiftScore DESC, pc.CoOccurrenceOrders DESC;