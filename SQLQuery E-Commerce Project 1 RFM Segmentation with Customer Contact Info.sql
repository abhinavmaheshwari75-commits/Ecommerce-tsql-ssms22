    WITH CustomerMetrics AS (
    SELECT
    c.CustomerID,
        c.FullName,
        c.Email,
        c.Phone,
        c.City,
        MAX(o.OrderDate) AS LastOrderDate,
        DATEDIFF(DAY, MAX(o.OrderDate), GETDATE()) AS RecencyDays,
        COUNT(DISTINCT o.OrderID) AS FrequencyOrders,
        SUM(o.NetAmount) AS MonetarySpend
    FROM Customers AS c
    INNER JOIN Orders AS o
        ON c.CustomerID = o.CustomerID
    WHERE o.OrderStatus IN ('Delivered', 'Completed')
      AND o.OrderDate >= DATEADD(YEAR, -2, GETDATE())
    GROUP BY
        c.CustomerID,
        c.FullName,
        c.Email,
        c.Phone,
        c.City
),
ScoredRFM AS (
    SELECT
        CustomerID,
        FullName,
        Email,
        Phone,
        City,
        RecencyDays,
        FrequencyOrders,
        MonetarySpend,
        NTILE(4) OVER (ORDER BY RecencyDays DESC) AS R_Score,
        NTILE(4) OVER (ORDER BY FrequencyOrders ASC) AS F_Score,
        NTILE(4) OVER (ORDER BY MonetarySpend ASC) AS M_Score
    FROM CustomerMetrics
)
SELECT
    CustomerID,
    FullName,
    Email,
    Phone,
    City,
    RecencyDays,
    FrequencyOrders,
    MonetarySpend,
    CAST(R_Score AS VARCHAR(1)) + CAST(F_Score AS VARCHAR(1)) + CAST(M_Score AS VARCHAR(1)) AS RFM_Code,
    CASE
        WHEN R_Score >= 3 AND F_Score >= 3 AND M_Score >= 3 THEN 'Champions'
        WHEN F_Score >= 3 THEN 'Loyal Customers'
        WHEN R_Score <= 2 AND M_Score >= 3 THEN 'At-Risk High Value'
        ELSE 'Standard / Growing'
    END AS LifecycleSegment
FROM ScoredRFM
ORDER BY MonetarySpend DESC, RecencyDays ASC;
GO