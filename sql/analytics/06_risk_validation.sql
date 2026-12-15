SET NOCOUNT ON;
DECLARE @checks TABLE (check_name NVARCHAR(160), actual BIGINT, expected BIGINT);
INSERT INTO @checks VALUES
('feature rows',(SELECT COUNT_BIG(*) FROM dbo.vw_customer_risk_features),30000),
('duplicate feature IDs',(SELECT COUNT_BIG(*) FROM (SELECT customer_id FROM dbo.vw_customer_risk_features GROUP BY customer_id HAVING COUNT_BIG(*)>1)x),0),
('feature IDs missing from source',(SELECT COUNT_BIG(*) FROM dbo.dim_customer c LEFT JOIN dbo.vw_customer_risk_features f ON c.customer_id=f.customer_id WHERE f.customer_id IS NULL),0),
('duplicate flag IDs',(SELECT COUNT_BIG(*) FROM (SELECT customer_id FROM dbo.vw_customer_warning_flags GROUP BY customer_id HAVING COUNT_BIG(*)>1)x),0),
('segment rows',(SELECT COUNT_BIG(*) FROM dbo.vw_customer_risk_segments),30000),
('duplicate segment IDs',(SELECT COUNT_BIG(*) FROM (SELECT customer_id FROM dbo.vw_customer_risk_segments GROUP BY customer_id HAVING COUNT_BIG(*)>1)x),0),
('missing segment IDs',(SELECT COUNT_BIG(*) FROM dbo.dim_customer c LEFT JOIN dbo.vw_customer_risk_segments s ON c.customer_id=s.customer_id WHERE s.customer_id IS NULL),0),
('unknown segment names',(SELECT COUNT_BIG(*) FROM dbo.vw_customer_risk_segments WHERE monitoring_segment NOT IN ('Low Monitoring Priority','Medium Monitoring Priority','High Monitoring Priority','Unknown/Insufficient Data') OR monitoring_segment IS NULL),0),
('known outcomes',(SELECT COUNT_BIG(default_next_month) FROM dbo.fact_payment_outcome),30000),
('positive outcomes',(SELECT COUNT_BIG(*) FROM dbo.fact_payment_outcome WHERE default_next_month=1),6636),
('invalid warning values',(SELECT COUNT_BIG(*) FROM dbo.vw_customer_warning_flags w CROSS APPLY (VALUES (w.persistent_positive_pay),(w.consecutive_positive_pay),(w.elevated_latest_pay),(w.high_bill_to_limit),(w.above_limit_bill),(w.recent_positive_pay_entry),(w.recent_positive_code_increase),(w.zero_payment_positive_bill)) v(f) WHERE v.f IS NOT NULL AND v.f NOT IN (0,1)),0),
('ratio returned for nonpositive limit',(SELECT COUNT_BIG(*) FROM dbo.vw_customer_risk_features WHERE (credit_limit<=0 OR credit_limit IS NULL) AND latest_bill_to_limit_ratio IS NOT NULL),0),
('ratio flag subset violation',(SELECT COUNT_BIG(*) FROM dbo.vw_customer_warning_flags WHERE above_limit_bill=1 AND high_bill_to_limit<>1),0),
('monthly fact has target',(SELECT COUNT_BIG(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.fact_monthly_credit_card') AND name='default_next_month'),0),
('target references in upstream risk view definitions',(SELECT COUNT_BIG(*) FROM sys.sql_modules WHERE object_id IN (OBJECT_ID('dbo.vw_customer_risk_features'),OBJECT_ID('dbo.vw_customer_warning_flags'),OBJECT_ID('dbo.vw_customer_risk_segments')) AND (definition LIKE '%fact_payment_outcome%' OR definition LIKE '%default_next_month%')),0),
('outcome customer IDs missing in dim',(SELECT COUNT_BIG(*) FROM dbo.fact_payment_outcome o LEFT JOIN dbo.dim_customer c ON c.customer_id=o.customer_id WHERE c.customer_id IS NULL),0);
SELECT check_name,actual,expected,CASE WHEN actual=expected THEN 'PASS' ELSE 'FAIL' END result FROM @checks;
IF EXISTS(SELECT 1 FROM @checks WHERE actual<>expected) THROW 51003,'Risk validation failed',1;
