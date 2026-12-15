SET NOCOUNT ON;
DECLARE @checks TABLE (check_name NVARCHAR(100), actual BIGINT, expected BIGINT);
INSERT INTO @checks VALUES
('customers', (SELECT COUNT_BIG(*) FROM dbo.dim_customer), 30000),
('months', (SELECT COUNT_BIG(*) FROM dbo.dim_month), 6),
('monthly rows', (SELECT COUNT_BIG(*) FROM dbo.fact_monthly_credit_card), 180000),
('outcomes', (SELECT COUNT_BIG(*) FROM dbo.fact_payment_outcome), 30000),
('positive outcomes', (SELECT COUNT_BIG(*) FROM dbo.fact_payment_outcome WHERE default_next_month=1), 6636),
('bill amount total', (SELECT COALESCE(SUM(bill_amount),0) FROM dbo.fact_monthly_credit_card), 8095850136),
('payment amount total', (SELECT COALESCE(SUM(payment_amount),0) FROM dbo.fact_monthly_credit_card), 949541777),
('orphan monthly customers', (SELECT COUNT_BIG(*) FROM dbo.fact_monthly_credit_card f LEFT JOIN dbo.dim_customer c ON c.customer_id=f.customer_id WHERE c.customer_id IS NULL), 0),
('orphan monthly months', (SELECT COUNT_BIG(*) FROM dbo.fact_monthly_credit_card f LEFT JOIN dbo.dim_month m ON m.reporting_month=f.reporting_month WHERE m.reporting_month IS NULL), 0),
('orphan outcome customers', (SELECT COUNT_BIG(*) FROM dbo.fact_payment_outcome f LEFT JOIN dbo.dim_customer c ON c.customer_id=f.customer_id WHERE c.customer_id IS NULL), 0),
('duplicate customers', (SELECT COUNT_BIG(*) FROM (SELECT customer_id FROM dbo.dim_customer GROUP BY customer_id HAVING COUNT_BIG(*)>1) d), 0),
('duplicate months', (SELECT COUNT_BIG(*) FROM (SELECT reporting_month FROM dbo.dim_month GROUP BY reporting_month HAVING COUNT_BIG(*)>1) d), 0),
('duplicate customer-month keys', (SELECT COUNT_BIG(*) FROM (SELECT customer_id, reporting_month FROM dbo.fact_monthly_credit_card GROUP BY customer_id, reporting_month HAVING COUNT_BIG(*)>1) d), 0),
('duplicate outcomes', (SELECT COUNT_BIG(*) FROM (SELECT customer_id FROM dbo.fact_payment_outcome GROUP BY customer_id HAVING COUNT_BIG(*)>1) d), 0),
('customers without six months', (SELECT COUNT_BIG(*) FROM dbo.dim_customer c WHERE (SELECT COUNT_BIG(*) FROM dbo.fact_monthly_credit_card f WHERE f.customer_id=c.customer_id) <> 6), 0),
('unexpected months', (SELECT COUNT_BIG(*) FROM dbo.dim_month WHERE reporting_month NOT IN ('20050401','20050501','20050601','20050701','20050801','20050901')), 0),
('target column in monthly fact', (SELECT COUNT_BIG(*) FROM sys.columns WHERE object_id=OBJECT_ID(N'dbo.fact_monthly_credit_card') AND name=N'default_next_month'), 0),
('disabled or untrusted foreign keys', (SELECT COUNT_BIG(*) FROM sys.foreign_keys WHERE parent_object_id IN (OBJECT_ID(N'dbo.fact_monthly_credit_card'),OBJECT_ID(N'dbo.fact_payment_outcome')) AND (is_disabled=1 OR is_not_trusted=1)), 0),
('expected foreign keys', (SELECT COUNT_BIG(*) FROM sys.foreign_keys WHERE name IN (N'FK_monthly_customer',N'FK_monthly_month',N'FK_outcome_customer') AND parent_object_id IN (OBJECT_ID(N'dbo.fact_monthly_credit_card'),OBJECT_ID(N'dbo.fact_payment_outcome'))), 3);
SELECT check_name, actual, expected, CASE WHEN actual=expected THEN 'PASS' ELSE 'FAIL' END AS result FROM @checks;
IF EXISTS (SELECT 1 FROM @checks WHERE actual<>expected)
    THROW 51000, 'SQL import validation failed; transaction will be rolled back.', 1;
