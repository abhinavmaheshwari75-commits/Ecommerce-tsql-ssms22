USE PortfolioProjectsDB;
GO

WITH WaveItems AS (
    SELECT
        pw.WaveID,
        o.OrderID,
        c.FullName AS CustomerName,
        p.SKU,
        p.ProductName,
        wl.ZoneCode,
        TRY_CAST(SUBSTRING(wl.AisleCode, PATINDEX('%[0-9]%', wl.AisleCode + '0'), 10) AS INT) AS AisleNum,
        wl.AisleCode,
        wl.BayCode,
        wl.ShelfLevel,
        oi.Quantity AS QuantityToPick
    FROM dbo.PickWaves AS pw
    INNER JOIN dbo.Orders AS o ON pw.WaveID = o.WaveID
    INNER JOIN dbo.Customers AS c ON o.CustomerID = c.CustomerID
    INNER JOIN dbo.OrderItems AS oi ON o.OrderID = oi.OrderID
    INNER JOIN dbo.Products AS p ON oi.ProductID = p.ProductID
    INNER JOIN dbo.WarehouseBins AS wl
        ON p.ProductID = wl.ProductID
       AND pw.WarehouseID = wl.WarehouseID
    WHERE pw.WaveID = 9001
)
SELECT
    WaveID,
    ZoneCode,
    AisleCode,
    BayCode,
    ShelfLevel,
    OrderID,
    CustomerName,
    SKU,
    ProductName,
    QuantityToPick,
    ROW_NUMBER() OVER (
        PARTITION BY WaveID
        ORDER BY
            ZoneCode ASC,
            ISNULL(AisleNum, 0) ASC,
            CASE WHEN ISNULL(AisleNum, 0) % 2 = 1 THEN BayCode END ASC,
            CASE WHEN ISNULL(AisleNum, 0) % 2 = 0 THEN BayCode END DESC,
            ShelfLevel ASC
    ) AS PickSequenceStep
FROM WaveItems
ORDER BY PickSequenceStep;
GO