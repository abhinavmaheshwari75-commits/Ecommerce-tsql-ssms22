USE PortfolioProjectsDB;
GO

IF OBJECT_ID('dbo.trg_Orders_LoyaltyAccrual', 'TR') IS NOT NULL
    DROP TRIGGER dbo.trg_Orders_LoyaltyAccrual;
GO

CREATE TRIGGER dbo.trg_Orders_LoyaltyAccrual
ON dbo.Orders
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(OrderStatus)
        RETURN;

    ;WITH NewlyDelivered AS (
        SELECT
            i.OrderID,
            i.CustomerID,
            i.NetAmount,
            c.LoyaltyTier
        FROM inserted AS i
        INNER JOIN deleted AS d ON i.OrderID = d.OrderID
        INNER JOIN dbo.Customers AS c ON i.CustomerID = c.CustomerID
        WHERE i.OrderStatus = 'Delivered'
          AND d.OrderStatus <> 'Delivered'
          AND NOT EXISTS (
              SELECT 1 FROM dbo.LoyaltyTransactions AS lt WHERE lt.SourceOrderID = i.OrderID
          )
    )
    INSERT INTO dbo.LoyaltyTransactions (CustomerID, SourceOrderID, PointsAwarded, TransactionType, CreatedAt)
    SELECT
        CustomerID,
        OrderID,
        CAST(
            FLOOR(NetAmount / 10.0) *
            CASE LoyaltyTier
                WHEN 'Platinum' THEN 2.0
                WHEN 'Gold' THEN 1.5
                ELSE 1.0
            END AS INT
        ),
        'OrderDeliveryReward',
        SYSUTCDATETIME()
    FROM NewlyDelivered
    WHERE FLOOR(NetAmount / 10.0) > 0;

    UPDATE c
    SET LoyaltyTier = CASE
        WHEN agg.TotalPoints >= 10000 THEN 'Platinum'
        WHEN agg.TotalPoints >= 3000 THEN 'Gold'
        ELSE 'Silver'
    END
    FROM dbo.Customers AS c
    INNER JOIN (
        SELECT lt.CustomerID, SUM(lt.PointsAwarded) AS TotalPoints
        FROM dbo.LoyaltyTransactions AS lt
        WHERE lt.CustomerID IN (SELECT DISTINCT CustomerID FROM inserted)
        GROUP BY lt.CustomerID
    ) AS agg ON c.CustomerID = agg.CustomerID;
END;
GO