USE PortfolioProjectsDB;
GO

-- Step 1: Create FXRates table if it does not already exist
IF OBJECT_ID('dbo.FXRates', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.FXRates (
        FXRateID INT IDENTITY(1,1) PRIMARY KEY,
        CurrencyCode CHAR(3) NOT NULL,
        RateToBase DECIMAL(18,8) NOT NULL, -- Multiplier to convert CurrencyCode into USD
        RateDate DATE NOT NULL,
        SourceProvider NVARCHAR(80) DEFAULT 'CentralBankFeed',
        CONSTRAINT UQ_FXRates_Currency_Date UNIQUE (CurrencyCode, RateDate)
    );
END
GO

-- Step 2: Insert sample historical and recent exchange rates
INSERT INTO dbo.FXRates (CurrencyCode, RateToBase, RateDate, SourceProvider)
SELECT v.CurrencyCode, v.RateToBase, v.RateDate, v.SourceProvider
FROM (VALUES
    ('USD', 1.00000000, CAST(DATEADD(DAY, -30, GETDATE()) AS DATE), 'ReferenceRate'),
    ('INR', 0.01190000, CAST(DATEADD(DAY, -10, GETDATE()) AS DATE), 'RBI_Reference'),
    ('INR', 0.01185000, CAST(DATEADD(DAY, -2,  GETDATE()) AS DATE), 'RBI_Reference'),
    ('EUR', 1.08500000, CAST(DATEADD(DAY, -10, GETDATE()) AS DATE), 'ECB_Reference'),
    ('EUR', 1.09100000, CAST(DATEADD(DAY, -1,  GETDATE()) AS DATE), 'ECB_Reference'),
    ('GBP', 1.27200000, CAST(DATEADD(DAY, -10, GETDATE()) AS DATE), 'BoE_Reference'),
    ('GBP', 1.26800000, CAST(DATEADD(DAY, -1,  GETDATE()) AS DATE), 'BoE_Reference')
) AS v(CurrencyCode, RateToBase, RateDate, SourceProvider)
WHERE NOT EXISTS (
    SELECT 1
    FROM dbo.FXRates AS existing
    WHERE existing.CurrencyCode = v.CurrencyCode
      AND existing.RateDate = v.RateDate
);
GO

-- Step 3: Add sample foreign-currency orders so Project 8 returns multi-currency rows
INSERT INTO dbo.Orders (
    CustomerID, OrderDate, SettledDate, OrderStatus,
    CurrencyCode, OrderTotalLocal, NetAmount, PromoCode,
    DeviceFingerprint, ShippingAddressLine1, PostalCode
)
SELECT v.CustomerID, v.OrderDate, v.SettledDate, v.OrderStatus,
       v.CurrencyCode, v.OrderTotalLocal, v.NetAmount, v.PromoCode,
       v.DeviceFingerprint, v.ShippingAddressLine1, v.PostalCode
FROM (VALUES
    (1, DATEADD(DAY, -8, GETDATE()), DATEADD(DAY, -2, GETDATE()), 'Delivered', 'INR', 75000.00, 75000.00, NULL, 'DEV-AAA', '12 MG Road', '110001'),
    (2, DATEADD(DAY, -6, GETDATE()), DATEADD(DAY, -1, GETDATE()), 'Delivered', 'EUR', 1200.00,  1200.00,  NULL, 'DEV-BBB', '45 Marine Drive', '400001'),
    (4, DATEADD(DAY, -5, GETDATE()), NULL,                       'Paid',      'GBP', 650.00,   650.00,   NULL, 'DEV-DDD', '99 Indiranagar', '560038')
) AS v(CustomerID, OrderDate, SettledDate, OrderStatus, CurrencyCode, OrderTotalLocal, NetAmount, PromoCode, DeviceFingerprint, ShippingAddressLine1, PostalCode)
WHERE NOT EXISTS (
    SELECT 1
    FROM dbo.Orders AS o
    WHERE o.CustomerID = v.CustomerID
      AND o.CurrencyCode = v.CurrencyCode
      AND o.OrderTotalLocal = v.OrderTotalLocal
);
GO

-- Step 4: Revised Project 8 Query - Point-in-Time FX Conversion & Settlement Variance
SELECT
    o.OrderID,
    c.FullName AS CustomerName,
    c.Email AS CustomerEmail,
    c.City AS CustomerCity,
    o.OrderStatus,
    o.CurrencyCode,
    o.OrderTotalLocal,
    CAST(o.OrderDate AS DATE) AS OrderDate,
    CAST(ISNULL(o.SettledDate, GETDATE()) AS DATE) AS ValuationDate,
    ISNULL(fx_order.RateToBase, 1.0) AS OrderDateRateToUSD,
    ISNULL(fx_settle.RateToBase, ISNULL(fx_order.RateToBase, 1.0)) AS SettlementDateRateToUSD,
    CAST(o.OrderTotalLocal * ISNULL(fx_order.RateToBase, 1.0) AS DECIMAL(14, 2)) AS BookingValueUSD,
    CAST(
        o.OrderTotalLocal * ISNULL(fx_settle.RateToBase, ISNULL(fx_order.RateToBase, 1.0))
        AS DECIMAL(14, 2)
    ) AS SettlementValueUSD,
    CAST(
        (o.OrderTotalLocal * ISNULL(fx_settle.RateToBase, ISNULL(fx_order.RateToBase, 1.0)))
        - (o.OrderTotalLocal * ISNULL(fx_order.RateToBase, 1.0))
        AS DECIMAL(14, 2)
    ) AS FXGainLossUSD
FROM dbo.Orders AS o
INNER JOIN dbo.Customers AS c
    ON o.CustomerID = c.CustomerID
OUTER APPLY (
    SELECT TOP (1) r.RateToBase
    FROM dbo.FXRates AS r
    WHERE r.CurrencyCode = o.CurrencyCode
      AND r.RateDate <= CAST(o.OrderDate AS DATE)
    ORDER BY r.RateDate DESC
) AS fx_order
OUTER APPLY (
    SELECT TOP (1) r.RateToBase
    FROM dbo.FXRates AS r
    WHERE r.CurrencyCode = o.CurrencyCode
      AND r.RateDate <= CAST(ISNULL(o.SettledDate, GETDATE()) AS DATE)
    ORDER BY r.RateDate DESC
) AS fx_settle
WHERE o.CurrencyCode <> 'USD'
ORDER BY o.OrderID DESC;
GO