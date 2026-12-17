USE PortfolioProjectsDB;
GO

SELECT
    gc.GiftCardID,
    gc.RecipientEmail,
    c.FullName AS PurchaserName,
    c.Phone AS PurchaserPhone,
    gc.IssuedDate,
    gc.ExpiresAt,
    gc.InitialAmount,
    gc.RemainingBalance,
    DATEDIFF(MONTH, gc.IssuedDate, SYSUTCDATETIME()) AS MonthsSinceIssue,
    CASE
        WHEN gc.RemainingBalance = 0 THEN 'Fully Redeemed'
        WHEN gc.ExpiresAt IS NOT NULL AND gc.ExpiresAt < SYSUTCDATETIME() THEN 'Expired Unredeemed'
        WHEN DATEDIFF(MONTH, gc.IssuedDate, SYSUTCDATETIME()) >= 24 THEN 'Breakage Eligible'
        ELSE 'Active Liability'
    END AS LiabilityBucket
FROM dbo.GiftCards AS gc
LEFT JOIN dbo.Customers AS c ON gc.PurchaserCustomerID = c.CustomerID
WHERE gc.RemainingBalance > 0
ORDER BY MonthsSinceIssue DESC, gc.RemainingBalance DESC;
GO