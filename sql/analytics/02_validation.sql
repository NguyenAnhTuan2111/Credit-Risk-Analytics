SET NOCOUNT ON;
DECLARE @checks TABLE (check_name NVARCHAR(120), actual DECIMAL(38,8), expected DECIMAL(38,8));
INSERT INTO @checks VALUES
('Snapshot customers', (SELECT total_customers FROM dbo.vw_portfolio_snapshot), 30000),
('Monthly rows', (SELECT SUM(customer_month_count) FROM dbo.vw_monthly_portfolio_repayment), 180000),
('Months with 30000 rows', (SELECT COUNT_BIG(*) FROM dbo.vw_monthly_portfolio_repayment WHERE customer_month_count=30000), 6),
('Six month total bill', (SELECT SUM(total_bill_amount) FROM dbo.vw_monthly_portfolio_repayment), 8095850136),
('Six month total payment', (SELECT SUM(total_payment_amount) FROM dbo.vw_monthly_portfolio_repayment), 949541777),
('Duplicate monthly detail keys', (SELECT COUNT_BIG(*) FROM (SELECT customer_id,reporting_month FROM dbo.vw_monthly_customer_metrics GROUP BY customer_id,reporting_month HAVING COUNT_BIG(*)<>1) x), 0),
('Missing detail records', (SELECT COUNT_BIG(*) FROM dbo.fact_monthly_credit_card f LEFT JOIN dbo.vw_monthly_customer_metrics v ON f.customer_id=v.customer_id AND f.reporting_month=v.reporting_month WHERE v.customer_id IS NULL), 0),
('Snapshot missing limit', (SELECT COUNT_BIG(*) FROM dbo.vw_customer_credit_snapshot WHERE credit_limit IS NULL), 0),
('Credit limit varies by customer', (SELECT COUNT_BIG(*) FROM (SELECT customer_id FROM dbo.fact_monthly_credit_card GROUP BY customer_id HAVING MIN(credit_limit)<>MAX(credit_limit)) x), 0),
('Snapshot total vs independent one-month total', (SELECT total_credit_limit FROM dbo.vw_portfolio_snapshot), (SELECT SUM(CAST(credit_limit AS DECIMAL(38,0))) FROM dbo.fact_monthly_credit_card WHERE reporting_month='20050901')),
('Naive six-month limit sum equals six snapshots', (SELECT SUM(CAST(credit_limit AS DECIMAL(38,0))) FROM dbo.fact_monthly_credit_card), (SELECT total_credit_limit*6 FROM dbo.vw_portfolio_snapshot)),
('Snapshot average mismatches independent one-month average', (SELECT COUNT_BIG(*) FROM dbo.vw_portfolio_snapshot WHERE average_credit_limit <> (SELECT AVG(CAST(credit_limit AS DECIMAL(28,4))) FROM dbo.fact_monthly_credit_card WHERE reporting_month='20050901')), 0),
('Sum of limit bands covers customers', (SELECT SUM(customer_count) FROM dbo.vw_credit_limit_distribution), (SELECT COUNT_BIG(*) FROM dbo.dim_customer)),
('Sum of limit bands matches snapshot', (SELECT SUM(total_credit_limit) FROM dbo.vw_credit_limit_distribution), (SELECT total_credit_limit FROM dbo.vw_portfolio_snapshot)),
('Bill band unclassified rows', (SELECT COUNT_BIG(*) FROM dbo.vw_monthly_customer_metrics WHERE bill_to_limit_band IS NULL), 0),
('Payment band unclassified rows', (SELECT COUNT_BIG(*) FROM dbo.vw_monthly_customer_metrics WHERE payment_amount_band IS NULL), 0),
('Bill bands missing or double count per month', (SELECT COUNT_BIG(*) FROM (SELECT s.reporting_month FROM dbo.vw_monthly_portfolio_repayment s LEFT JOIN dbo.vw_monthly_bill_to_limit_distribution d ON d.reporting_month=s.reporting_month GROUP BY s.reporting_month,s.customer_month_count HAVING COALESCE(SUM(d.customer_count),0)<>s.customer_month_count) x), 0),
('Payment bands missing or double count per month', (SELECT COUNT_BIG(*) FROM (SELECT s.reporting_month FROM dbo.vw_monthly_portfolio_repayment s LEFT JOIN dbo.vw_monthly_payment_distribution d ON d.reporting_month=s.reporting_month GROUP BY s.reporting_month,s.customer_month_count HAVING COALESCE(SUM(d.customer_count),0)<>s.customer_month_count) x), 0),
('Nonpositive credit limits', (SELECT COUNT_BIG(*) FROM dbo.fact_monthly_credit_card WHERE credit_limit<=0), 0),
('Zero monthly total bill denominators', (SELECT COUNT_BIG(*) FROM dbo.vw_monthly_portfolio_repayment WHERE total_bill_amount=0), 0),
('Missing or extra ratio for denominator', (SELECT COUNT_BIG(*) FROM dbo.vw_monthly_customer_metrics WHERE (credit_limit<=0 AND bill_to_limit_ratio IS NOT NULL) OR (credit_limit>0 AND bill_to_limit_ratio IS NULL)), 0),
('Zero denominator yields NULL', (SELECT COUNT_BIG(*) FROM (SELECT CAST(1 AS DECIMAL(28,8))/NULLIF(CAST(0 AS DECIMAL(28,8)),0) AS ratio) x WHERE ratio IS NULL), 1),
('Monthly totals independently match source', (SELECT COUNT_BIG(*) FROM dbo.vw_monthly_portfolio_repayment v JOIN (SELECT reporting_month,SUM(CAST(bill_amount AS DECIMAL(38,0))) b,SUM(CAST(payment_amount AS DECIMAL(38,0))) p, AVG(CAST(bill_amount AS DECIMAL(28,4))) ab, AVG(CAST(payment_amount AS DECIMAL(28,4))) ap, SUM(CAST(CASE WHEN payment_amount=0 THEN 1 ELSE 0 END AS BIGINT)) z FROM dbo.fact_monthly_credit_card GROUP BY reporting_month) f ON f.reporting_month=v.reporting_month WHERE v.total_bill_amount<>f.b OR v.total_payment_amount<>f.p OR v.average_bill_amount<>f.ab OR v.average_payment_amount<>f.ap OR v.zero_payment_customers<>f.z), 0),
('Monthly ratios independently match source', (SELECT COUNT_BIG(*) FROM dbo.vw_monthly_portfolio_repayment v JOIN (SELECT reporting_month,SUM(CAST(bill_amount AS DECIMAL(28,8))) b,SUM(CAST(payment_amount AS DECIMAL(28,8))) p, COUNT_BIG(*) n,SUM(CAST(CASE WHEN payment_amount=0 THEN 1 ELSE 0 END AS BIGINT)) z FROM dbo.fact_monthly_credit_card GROUP BY reporting_month) f ON f.reporting_month=v.reporting_month WHERE ABS(v.aggregate_payment_to_bill_ratio - CAST(f.p AS DECIMAL(28,8))/NULLIF(CAST(f.b AS DECIMAL(28,8)),0))>0.000000001 OR ABS(v.zero_payment_share - CAST(f.z AS DECIMAL(28,8))/NULLIF(f.n,0))>0.000000001), 0);
SELECT check_name,actual,expected,CASE WHEN actual=expected THEN 'PASS' ELSE 'FAIL' END AS result FROM @checks;
IF EXISTS (SELECT 1 FROM @checks WHERE actual<>expected) THROW 51001, 'Analytics validation failed', 1;
