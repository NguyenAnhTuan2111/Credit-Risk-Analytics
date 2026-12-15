CREATE OR ALTER VIEW dbo.vw_customer_credit_snapshot AS
WITH ranked AS (
    SELECT customer_id, credit_limit, reporting_month,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY reporting_month DESC) AS rn
    FROM dbo.fact_monthly_credit_card
)
SELECT c.customer_id, r.credit_limit, r.reporting_month AS source_record_month
FROM dbo.dim_customer c
LEFT JOIN ranked r ON r.customer_id = c.customer_id AND r.rn = 1;
GO
CREATE OR ALTER VIEW dbo.vw_portfolio_snapshot AS
SELECT COUNT_BIG(*) AS total_customers,
       COUNT_BIG(credit_limit) AS customers_with_credit_limit,
       SUM(CAST(credit_limit AS DECIMAL(38,0))) AS total_credit_limit,
       AVG(CAST(credit_limit AS DECIMAL(28,4))) AS average_credit_limit
FROM dbo.vw_customer_credit_snapshot;
GO
CREATE OR ALTER VIEW dbo.vw_credit_limit_distribution AS
WITH classified AS (
    SELECT customer_id, credit_limit,
       CASE WHEN credit_limit IS NULL THEN 'Unknown'
            WHEN credit_limit < 0 THEN 'Negative'
            WHEN credit_limit = 0 THEN 'Zero'
            WHEN credit_limit <= 50000 THEN '(0, 50000]'
            WHEN credit_limit <= 100000 THEN '(50000, 100000]'
            WHEN credit_limit <= 200000 THEN '(100000, 200000]'
            WHEN credit_limit <= 500000 THEN '(200000, 500000]'
            ELSE '>500000' END AS credit_limit_band
    FROM dbo.vw_customer_credit_snapshot
)
SELECT credit_limit_band, COUNT_BIG(*) AS customer_count,
       SUM(CAST(credit_limit AS DECIMAL(38,0))) AS total_credit_limit,
       AVG(CAST(credit_limit AS DECIMAL(28,4))) AS average_credit_limit
FROM classified GROUP BY credit_limit_band;
GO
CREATE OR ALTER VIEW dbo.vw_monthly_customer_metrics AS
SELECT f.customer_id, f.reporting_month, f.credit_limit, f.bill_amount, f.payment_amount,
       CASE WHEN f.credit_limit > 0 THEN CAST(f.bill_amount AS DECIMAL(28,8)) / NULLIF(CAST(f.credit_limit AS DECIMAL(28,8)), 0) END AS bill_to_limit_ratio,
       CASE WHEN f.credit_limit <= 0 THEN 'Undefined (limit <= 0)'
            WHEN f.bill_amount < 0 THEN 'Negative'
            WHEN f.bill_amount = 0 THEN 'Zero'
            WHEN CAST(f.bill_amount AS DECIMAL(38,0))*100 <= CAST(f.credit_limit AS DECIMAL(38,0))*30 THEN '(0%, 30%]'
            WHEN CAST(f.bill_amount AS DECIMAL(38,0))*100 <= CAST(f.credit_limit AS DECIMAL(38,0))*60 THEN '(30%, 60%]'
            WHEN CAST(f.bill_amount AS DECIMAL(38,0))*100 <= CAST(f.credit_limit AS DECIMAL(38,0))*90 THEN '(60%, 90%]'
            WHEN f.bill_amount <= f.credit_limit THEN '(90%, 100%]'
            ELSE '>100%' END AS bill_to_limit_band,
       CASE WHEN f.payment_amount < 0 THEN 'Negative'
            WHEN f.payment_amount = 0 THEN 'Zero'
            WHEN f.payment_amount <= 1000 THEN '(0, 1000]'
            WHEN f.payment_amount <= 5000 THEN '(1000, 5000]'
            WHEN f.payment_amount <= 10000 THEN '(5000, 10000]'
            WHEN f.payment_amount <= 50000 THEN '(10000, 50000]'
            ELSE '>50000' END AS payment_amount_band
FROM dbo.fact_monthly_credit_card f;
GO
CREATE OR ALTER VIEW dbo.vw_monthly_bill_to_limit_distribution AS
SELECT reporting_month, bill_to_limit_band, COUNT_BIG(*) AS customer_count
FROM dbo.vw_monthly_customer_metrics
GROUP BY reporting_month, bill_to_limit_band;
GO
CREATE OR ALTER VIEW dbo.vw_monthly_payment_distribution AS
SELECT reporting_month, payment_amount_band, COUNT_BIG(*) AS customer_count
FROM dbo.vw_monthly_customer_metrics
GROUP BY reporting_month, payment_amount_band;
GO
CREATE OR ALTER VIEW dbo.vw_monthly_portfolio_repayment AS
WITH monthly AS (
    SELECT f.reporting_month, COUNT_BIG(*) AS customer_month_count,
           SUM(CAST(f.bill_amount AS DECIMAL(38,0))) AS total_bill_amount,
           AVG(CAST(f.bill_amount AS DECIMAL(28,4))) AS average_bill_amount,
           SUM(CAST(f.payment_amount AS DECIMAL(38,0))) AS total_payment_amount,
           AVG(CAST(f.payment_amount AS DECIMAL(28,4))) AS average_payment_amount,
           SUM(CAST(CASE WHEN f.payment_amount=0 THEN 1 ELSE 0 END AS BIGINT)) AS zero_payment_customers
    FROM dbo.fact_monthly_credit_card f JOIN dbo.dim_month m ON m.reporting_month=f.reporting_month
    GROUP BY f.reporting_month
), with_previous AS (
    SELECT *, LAG(total_payment_amount) OVER (ORDER BY reporting_month) AS previous_month_payment_amount
    FROM monthly
)
SELECT *,
       CAST(zero_payment_customers AS DECIMAL(28,8)) / NULLIF(customer_month_count,0) AS zero_payment_share,
       CAST(total_payment_amount AS DECIMAL(28,8)) / NULLIF(CAST(total_bill_amount AS DECIMAL(28,8)),0) AS aggregate_payment_to_bill_ratio,
       total_payment_amount - previous_month_payment_amount AS payment_change_from_previous_month
FROM with_previous;
