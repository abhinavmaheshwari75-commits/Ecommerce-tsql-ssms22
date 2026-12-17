-- Dialect: T-SQL (SQL Server / Azure SQL in SSMS 22)
-- Project: E-Commerce Order Fulfillment, Delivery Delays & Review Impact

IF OBJECT_ID('dbo.order_reviews', 'U') IS NOT NULL DROP TABLE dbo.order_reviews;
IF OBJECT_ID('dbo.order_items', 'U') IS NOT NULL DROP TABLE dbo.order_items;
IF OBJECT_ID('dbo.orders', 'U') IS NOT NULL DROP TABLE dbo.orders;
IF OBJECT_ID('dbo.products', 'U') IS NOT NULL DROP TABLE dbo.products;
IF OBJECT_ID('dbo.sellers', 'U') IS NOT NULL DROP TABLE dbo.sellers;
IF OBJECT_ID('dbo.customers', 'U') IS NOT NULL DROP TABLE dbo.customers;
GO

-- 1. Customers Table
CREATE TABLE dbo.customers (
    customer_id VARCHAR(50) NOT NULL PRIMARY KEY,
    customer_unique_id VARCHAR(50) NOT NULL,
    customer_city VARCHAR(100) NULL,
    customer_state VARCHAR(10) NULL
);

-- 2. Sellers Table
CREATE TABLE dbo.sellers (
    seller_id VARCHAR(50) NOT NULL PRIMARY KEY,
    seller_city VARCHAR(100) NULL,
    seller_state VARCHAR(10) NULL
);

-- 3. Products Table
CREATE TABLE dbo.products (
    product_id VARCHAR(50) NOT NULL PRIMARY KEY,
    product_category_name VARCHAR(100) NULL,
    product_weight_g INT NULL,
    product_length_cm INT NULL,
    product_height_cm INT NULL,
    product_width_cm INT NULL
);

-- 4. Orders Table
CREATE TABLE dbo.orders (
    order_id VARCHAR(50) NOT NULL PRIMARY KEY,
    customer_id VARCHAR(50) NOT NULL REFERENCES dbo.customers(customer_id),
    order_status VARCHAR(30) NOT NULL,
    order_purchase_timestamp DATETIME2 NOT NULL,
    order_approved_at DATETIME2 NULL,
    order_delivered_carrier_date DATETIME2 NULL,
    order_delivered_customer_date DATETIME2 NULL,
    order_estimated_delivery_date DATETIME2 NOT NULL
);

-- 5. Order Items Table
CREATE TABLE dbo.order_items (
    order_id VARCHAR(50) NOT NULL REFERENCES dbo.orders(order_id),
    order_item_id INT NOT NULL,
    product_id VARCHAR(50) NOT NULL REFERENCES dbo.products(product_id),
    seller_id VARCHAR(50) NOT NULL REFERENCES dbo.sellers(seller_id),
    shipping_limit_date DATETIME2 NULL,
    price DECIMAL(10, 2) NOT NULL,
    freight_value DECIMAL(10, 2) NOT NULL,
    CONSTRAINT PK_order_items PRIMARY KEY (order_id, order_item_id)
);

-- 6. Order Reviews Table
CREATE TABLE dbo.order_reviews (
    review_id VARCHAR(50) NOT NULL PRIMARY KEY,
    order_id VARCHAR(50) NOT NULL REFERENCES dbo.orders(order_id),
    review_score INT NOT NULL CHECK (review_score BETWEEN 1 AND 5),
    review_creation_date DATETIME2 NULL
);
GO

-- Indexes for joins and status/date filters
CREATE INDEX IX_orders_customer ON dbo.orders(customer_id);
CREATE INDEX IX_orders_status ON dbo.orders(order_status);
CREATE INDEX IX_items_product ON dbo.order_items(product_id);
CREATE INDEX IX_items_seller ON dbo.order_items(seller_id);
CREATE INDEX IX_reviews_order ON dbo.order_reviews(order_id);
GO

-- Dialect: T-SQL (SQL Server / Azure SQL in SSMS 22)
-- Description: Sales trends, SLA delivery performance, seller handoffs, and review impact.

-- ============================================================================
-- QUERY 1: Monthly Gross Revenue, Order Volume & Average Order Value (AOV)
-- ============================================================================
WITH monthly_metrics AS (
    SELECT
        CAST(DATETRUNC(month, o.order_purchase_timestamp) AS DATE) AS order_month,
        COUNT(DISTINCT o.order_id) AS total_orders,
        CAST(SUM(oi.price + oi.freight_value) AS DECIMAL(12, 2)) AS gross_revenue,
        CAST(SUM(oi.price + oi.freight_value) * 1.0 / NULLIF(COUNT(DISTINCT o.order_id), 0) AS DECIMAL(12, 2)) AS avg_order_value
    FROM dbo.orders o
    INNER JOIN dbo.order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY DATETRUNC(month, o.order_purchase_timestamp)
)
SELECT
    order_month,
    total_orders,
    gross_revenue,
    avg_order_value,
    CAST(
        100.0 * (gross_revenue - LAG(gross_revenue) OVER (ORDER BY order_month))
        / NULLIF(LAG(gross_revenue) OVER (ORDER BY order_month), 0)
        AS DECIMAL(6, 2)
    ) AS mom_revenue_growth_pct
FROM monthly_metrics
ORDER BY order_month;


-- ============================================================================
-- QUERY 2: Top 10 Product Categories by Revenue & Share of Total Sales
-- ============================================================================
WITH category_sales AS (
    SELECT
        COALESCE(p.product_category_name, 'uncategorized') AS category,
        COUNT(DISTINCT oi.order_id) AS order_count,
        CAST(SUM(oi.price) AS DECIMAL(12, 2)) AS product_revenue
    FROM dbo.order_items oi
    INNER JOIN dbo.orders o ON oi.order_id = o.order_id
    LEFT JOIN dbo.products p ON oi.product_id = p.product_id
    WHERE o.order_status = 'delivered'
    GROUP BY COALESCE(p.product_category_name, 'uncategorized')
)
SELECT TOP 10
    category,
    order_count,
    product_revenue,
    CAST(100.0 * product_revenue / NULLIF(SUM(product_revenue) OVER (), 0) AS DECIMAL(6, 2)) AS revenue_share_pct
FROM category_sales
ORDER BY product_revenue DESC;


-- ============================================================================
-- QUERY 3: On-Time vs. Late Delivery SLA Breakdown
-- ============================================================================
SELECT
    CASE
        WHEN order_delivered_customer_date IS NULL THEN 'Missing Delivery Timestamp'
        WHEN order_delivered_customer_date <= order_estimated_delivery_date THEN 'On Time / Early'
        ELSE 'Late Delivery'
    END AS delivery_status,
    COUNT(*) AS total_orders,
    CAST(100.0 * COUNT(*) / NULLIF(SUM(COUNT(*)) OVER (), 0) AS DECIMAL(6, 2)) AS percentage_of_orders,
    CAST(
        AVG(DATEDIFF(hour, order_purchase_timestamp, order_delivered_customer_date) / 24.0)
        AS DECIMAL(6, 1)
    ) AS avg_actual_delivery_days
FROM dbo.orders
WHERE order_status = 'delivered'
GROUP BY
    CASE
        WHEN order_delivered_customer_date IS NULL THEN 'Missing Delivery Timestamp'
        WHEN order_delivered_customer_date <= order_estimated_delivery_date THEN 'On Time / Early'
        ELSE 'Late Delivery'
    END
ORDER BY total_orders DESC;


-- ============================================================================
-- QUERY 4: Impact of Delivery Delays on Customer Review Scores
-- ============================================================================
WITH delivery_reviews AS (
    SELECT
        o.order_id,
        r.review_score,
        DATEDIFF(day, o.order_estimated_delivery_date, o.order_delivered_customer_date) AS delay_days
    FROM dbo.orders o
    INNER JOIN dbo.order_reviews r ON o.order_id = r.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT
    CASE
        WHEN delay_days <= 0 THEN '1. On Time or Early'
        WHEN delay_days BETWEEN 1 AND 3 THEN '2. Late (1-3 Days)'
        WHEN delay_days BETWEEN 4 AND 7 THEN '3. Late (4-7 Days)'
        ELSE '4. Severely Late (8+ Days)'
    END AS delivery_bucket,
    COUNT(*) AS reviewed_orders,
    CAST(AVG(CAST(review_score AS FLOAT)) AS DECIMAL(4, 2)) AS avg_review_score,
    CAST(100.0 * SUM(CASE WHEN review_score = 1 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) AS DECIMAL(6, 2)) AS one_star_pct
FROM delivery_reviews
GROUP BY
    CASE
        WHEN delay_days <= 0 THEN '1. On Time or Early'
        WHEN delay_days BETWEEN 1 AND 3 THEN '2. Late (1-3 Days)'
        WHEN delay_days BETWEEN 4 AND 7 THEN '3. Late (4-7 Days)'
        ELSE '4. Severely Late (8+ Days)'
    END
ORDER BY delivery_bucket;


-- ============================================================================
-- QUERY 5: Worst-Performing Sellers by Late Dispatch Rate (Min. 20 Orders)
-- ============================================================================
SELECT TOP 15
    oi.seller_id,
    s.seller_state,
    COUNT(DISTINCT oi.order_id) AS total_orders,
    SUM(CASE WHEN o.order_delivered_carrier_date > oi.shipping_limit_date THEN 1 ELSE 0 END) AS late_handoffs,
    CAST(
        100.0 * SUM(CASE WHEN o.order_delivered_carrier_date > oi.shipping_limit_date THEN 1 ELSE 0 END)
        / NULLIF(COUNT(DISTINCT oi.order_id), 0)
        AS DECIMAL(6, 2)
    ) AS late_handoff_rate_pct
FROM dbo.order_items oi
INNER JOIN dbo.orders o ON oi.order_id = o.order_id
INNER JOIN dbo.sellers s ON oi.seller_id = s.seller_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_carrier_date IS NOT NULL
GROUP BY oi.seller_id, s.seller_state
HAVING COUNT(DISTINCT oi.order_id) >= 20
ORDER BY late_handoff_rate_pct DESC, total_orders DESC;


-- ============================================================================
-- QUERY 6: State-Level Freight Cost Ratio & Delivery Time Bottlenecks
-- ============================================================================
SELECT
    c.customer_state,
    COUNT(DISTINCT o.order_id) AS delivered_orders,
    CAST(AVG(oi.price) AS DECIMAL(10, 2)) AS avg_item_price,
    CAST(AVG(oi.freight_value) AS DECIMAL(10, 2)) AS avg_freight_cost,
    CAST(100.0 * SUM(oi.freight_value) / NULLIF(SUM(oi.price), 0) AS DECIMAL(6, 2)) AS freight_to_price_ratio_pct,
    CAST(
        AVG(DATEDIFF(hour, o.order_purchase_timestamp, o.order_delivered_customer_date) / 24.0)
        AS DECIMAL(6, 1)
    ) AS avg_transit_days
FROM dbo.orders o
INNER JOIN dbo.customers c ON o.customer_id = c.customer_id
INNER JOIN dbo.order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY c.customer_state
HAVING COUNT(DISTINCT o.order_id) >= 50
ORDER BY freight_to_price_ratio_pct DESC;