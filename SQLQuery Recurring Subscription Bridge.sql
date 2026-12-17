USE PortfolioProjectsDB;
GO

WITH SubMonthly AS (
    SELECT
        sb.SubscriptionID,
        sb.CustomerID,
        c.FullName,
        c.Email,
        sb.BillingMonth,
        CAST(sb.MonthlyRecurringRevenue AS DECIMAL(14, 2)) AS CurrentMRR,
        LAG(CAST(sb.MonthlyRecurringRevenue AS DECIMAL(14, 2))) OVER (
            PARTITION BY sb.SubscriptionID
            ORDER BY sb.BillingMonth
        ) AS PrevMRR
    FROM dbo.SubscriptionBillingHistory AS sb
    INNER JOIN dbo.Customers AS c ON sb.CustomerID = c.CustomerID
),
Classified AS (
    SELECT
        BillingMonth,
        SubscriptionID,
        CustomerID,
        FullName,
        Email,
        ISNULL(CurrentMRR, 0) AS CurrentMRR,
        ISNULL(PrevMRR, 0) AS PrevMRR,
        CASE
            WHEN PrevMRR IS NULL AND CurrentMRR > 0 THEN 'New'
            WHEN PrevMRR > 0 AND CurrentMRR = 0 THEN 'Churned'
            WHEN PrevMRR = 0 AND CurrentMRR > 0 THEN 'Reactivated'
            WHEN CurrentMRR > PrevMRR THEN 'Expansion'
            WHEN CurrentMRR < PrevMRR THEN 'Contraction'
            ELSE 'Unchanged'
        END AS BridgeCategory
    FROM SubMonthly
)
SELECT
    BillingMonth,
    SUM(CASE WHEN BridgeCategory = 'New' THEN CurrentMRR ELSE 0 END) AS NewMRR,
    SUM(CASE WHEN BridgeCategory = 'Reactivated' THEN CurrentMRR ELSE 0 END) AS ReactivatedMRR,
    SUM(CASE WHEN BridgeCategory = 'Expansion' THEN CurrentMRR - PrevMRR ELSE 0 END) AS ExpansionMRR,
    SUM(CASE WHEN BridgeCategory = 'Contraction' THEN PrevMRR - CurrentMRR ELSE 0 END) AS ContractionMRR,
    SUM(CASE WHEN BridgeCategory = 'Churned' THEN PrevMRR ELSE 0 END) AS ChurnedMRR,
    SUM(CurrentMRR) AS EndingMRR
FROM Classified
GROUP BY BillingMonth
ORDER BY BillingMonth DESC;
GO