SET NOCOUNT ON;
DECLARE @checks TABLE (check_name NVARCHAR(140), actual BIGINT, expected BIGINT);
INSERT INTO @checks VALUES
('Customers', (SELECT COUNT_BIG(*) FROM dbo.dim_customer),30000),
('Customer-month records', (SELECT COUNT_BIG(*) FROM dbo.fact_monthly_credit_card),180000),
('Duplicate customer-month rows', (SELECT COUNT_BIG(*) FROM (SELECT customer_id,reporting_month FROM dbo.fact_monthly_credit_card GROUP BY customer_id,reporting_month HAVING COUNT_BIG(*)>1) d),0),
('Months with 30000 rows', (SELECT COUNT_BIG(*) FROM (SELECT reporting_month FROM dbo.fact_monthly_credit_card GROUP BY reporting_month HAVING COUNT_BIG(*)=30000) d),6),
('Monthly PAY distributions missing or extra rows', (SELECT COUNT_BIG(*) FROM (SELECT reporting_month FROM dbo.vw_pay_status_monthly_distribution GROUP BY reporting_month HAVING SUM(customer_count)<>30000) d),0),
('Customers in summary', (SELECT COUNT_BIG(*) FROM dbo.vw_customer_pay_summary),30000),
('Positive monthly count mismatches source', (SELECT COUNT_BIG(*) FROM dbo.vw_pay_positive_monthly v JOIN (SELECT reporting_month,COUNT_BIG(*) n FROM dbo.fact_monthly_credit_card WHERE raw_repayment_status>0 GROUP BY reporting_month) s ON s.reporting_month=v.reporting_month WHERE v.positive_pay_customers<>s.n),0),
('Summary frequency mismatches source', (SELECT COUNT_BIG(*) FROM dbo.vw_customer_pay_summary v JOIN (SELECT customer_id,SUM(CAST(CASE WHEN raw_repayment_status>0 THEN 1 ELSE 0 END AS BIGINT)) n,MAX(raw_repayment_status) mx FROM dbo.fact_monthly_credit_card GROUP BY customer_id) s ON s.customer_id=v.customer_id WHERE v.positive_pay_months<>s.n OR v.maximum_raw_pay_code<>s.mx),0),
('Customer streaks exceed positive months', (SELECT COUNT_BIG(*) FROM dbo.vw_customer_pay_summary WHERE longest_positive_streak>positive_pay_months OR longest_positive_streak<0),0),
('Sample streak mismatches independent interval enumeration', (SELECT COUNT_BIG(*) FROM dbo.vw_customer_pay_summary s OUTER APPLY (SELECT MAX(n.n) AS longest FROM dbo.fact_monthly_credit_card start_row CROSS JOIN (VALUES (1),(2),(3),(4),(5),(6)) n(n) WHERE start_row.customer_id=s.customer_id AND (SELECT COUNT_BIG(*) FROM dbo.fact_monthly_credit_card f WHERE f.customer_id=s.customer_id AND f.reporting_month>=start_row.reporting_month AND f.reporting_month<DATEADD(month,n.n,start_row.reporting_month) AND f.raw_repayment_status>0)=n.n) x WHERE s.customer_id BETWEEN 1 AND 100 AND s.longest_positive_streak<>COALESCE(x.longest,0)),0),
('Transitions', (SELECT COUNT_BIG(*) FROM dbo.vw_pay_transitions),150000),
('Customers with more than five transitions', (SELECT COUNT_BIG(*) FROM (SELECT customer_id FROM dbo.vw_pay_transitions GROUP BY customer_id HAVING COUNT_BIG(*)>5) d),0),
('Customers without five transitions', (SELECT COUNT_BIG(*) FROM dbo.dim_customer c WHERE (SELECT COUNT_BIG(*) FROM dbo.vw_pay_transitions t WHERE t.customer_id=c.customer_id)<>5),0),
('April as destination', (SELECT COUNT_BIG(*) FROM dbo.vw_pay_transitions WHERE current_month='20050401'),0),
('Nonconsecutive month transitions', (SELECT COUNT_BIG(*) FROM dbo.vw_pay_transitions WHERE DATEADD(month,1,previous_month)<>current_month),0),
('Duplicate transition customer and destination', (SELECT COUNT_BIG(*) FROM (SELECT customer_id,current_month FROM dbo.vw_pay_transitions GROUP BY customer_id,current_month HAVING COUNT_BIG(*)>1) d),0),
('Matrix totals', (SELECT SUM(customer_count) FROM dbo.vw_pay_transition_matrix),150000),
('Matrix source groups rate sum differs from one', (SELECT COUNT_BIG(*) FROM (SELECT previous_month,current_month,previous_pay_code FROM dbo.vw_pay_transition_matrix GROUP BY previous_month,current_month,previous_pay_code HAVING ABS(SUM(transition_rate)-1)>0.00000001) d),0),
('Monthly positive comparisons do not partition transitions', (SELECT COUNT_BIG(*) FROM dbo.vw_positive_pay_transition_summary WHERE positive_code_increase+positive_code_decrease+positive_code_unchanged+not_comparable<>total_transitions),0),
('Transitions differing from independent previous-month join', (SELECT COUNT_BIG(*) FROM dbo.vw_pay_transitions t LEFT JOIN dbo.fact_monthly_credit_card p ON p.customer_id=t.customer_id AND p.reporting_month=DATEADD(month,-1,t.current_month) LEFT JOIN dbo.fact_monthly_credit_card c ON c.customer_id=t.customer_id AND c.reporting_month=t.current_month WHERE p.customer_id IS NULL OR c.customer_id IS NULL OR p.raw_repayment_status<>t.previous_pay_code OR c.raw_repayment_status<>t.current_pay_code OR p.reporting_month<>t.previous_month),0),
('Expected transitions missing from view', (SELECT COUNT_BIG(*) FROM dbo.fact_monthly_credit_card c JOIN dbo.fact_monthly_credit_card p ON p.customer_id=c.customer_id AND p.reporting_month=DATEADD(month,-1,c.reporting_month) LEFT JOIN dbo.vw_pay_transitions t ON t.customer_id=c.customer_id AND t.current_month=c.reporting_month WHERE t.customer_id IS NULL),0);
SELECT check_name,actual,expected,CASE WHEN actual=expected THEN 'PASS' ELSE 'FAIL' END AS result FROM @checks;
IF EXISTS (SELECT 1 FROM @checks WHERE actual<>expected) THROW 51002, 'PAY transition validation failed', 1;
