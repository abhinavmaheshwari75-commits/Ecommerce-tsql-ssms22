USE ads;
GO

-- Create Tables
CREATE TABLE users (
    user_id INT PRIMARY KEY,
    created_at DATETIME,
    country VARCHAR(50)
);

CREATE TABLE orders (
    order_id INT PRIMARY KEY,
    user_id INT FOREIGN KEY REFERENCES users(user_id),
    order_date DATETIME,
    order_status VARCHAR(20),
    total_amount DECIMAL(10,2)
);

-- Insert Dummy Data
INSERT INTO users VALUES 
(1, '2024-01-10', 'India'),
(2, '2024-02-15', 'USA'),
(3, '2024-03-01', 'UK');

INSERT INTO orders VALUES 
(101, 1, DATEADD(day, -5, GETDATE()), 'Completed', 250.00),
(102, 1, DATEADD(day, -20, GETDATE()), 'Completed', 150.00),
(103, 2, DATEADD(day, -90, GETDATE()), 'Completed', 50.00),
(104, 3, DATEADD(day, -2, GETDATE()), 'Completed', 500.00);
GO

USE ads;
GO

-- Step 1: Calculate raw RFM metrics per customer
WITH Raw_RFM AS (
    SELECT 
        u.user_id,
        DATEDIFF(day, MAX(o.order_date), GETDATE()) AS recency_days,
        COUNT(DISTINCT o.order_id) AS frequency_count,
        SUM(o.total_amount) AS monetary_value
    FROM users u
    JOIN orders o ON u.user_id = o.user_id
    WHERE o.order_status = 'Completed'
    GROUP BY u.user_id
),

-- Step 2: Assign scores from 1 to 4 using Window Functions
RFM_Scores AS (
    SELECT 
        user_id,
        recency_days,
        frequency_count,
        monetary_value,
        NTILE(4) OVER (ORDER BY recency_days DESC) AS r_score,   -- Recent purchase = higher rank
        NTILE(4) OVER (ORDER BY frequency_count ASC) AS f_score,  -- Frequent purchase = higher rank
        NTILE(4) OVER (ORDER BY monetary_value ASC) AS m_score    -- High spend = higher rank
    FROM Raw_RFM
)

-- Step 3: Segment customers into business tiers
SELECT 
    user_id,
    recency_days,
    frequency_count,
    monetary_value,
    (r_score + f_score + m_score) AS total_rfm_score,
    CASE 
        WHEN r_score = 4 AND f_score = 4 AND m_score = 4 THEN 'Champions / VIP'
        WHEN r_score >= 3 AND f_score >= 3 THEN 'Loyal Customers'
        WHEN r_score = 1 AND f_score >= 3 THEN 'At Risk / Need Attention'
        WHEN r_score = 1 AND f_score = 1 THEN 'Lost Customers'
        ELSE 'Regular Buyers'
    END AS customer_segment
FROM RFM_Scores
ORDER BY total_rfm_score DESC;