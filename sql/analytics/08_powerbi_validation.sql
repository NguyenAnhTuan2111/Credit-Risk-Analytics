SET NOCOUNT ON;
SELECT 'customers' metric,COUNT_BIG(*) actual,CONVERT(BIGINT,30000) expected FROM dbo.vw_pbi_customer
UNION ALL SELECT 'customer distinct',COUNT_BIG(DISTINCT customer_id),30000 FROM dbo.vw_pbi_customer
UNION ALL SELECT 'snapshot limit',SUM(credit_limit),5024529680 FROM dbo.vw_pbi_customer
UNION ALL SELECT 'monthly rows',COUNT_BIG(*),180000 FROM dbo.vw_pbi_monthly
UNION ALL SELECT 'outcome positives',COUNT_BIG(*),6636 FROM dbo.fact_payment_outcome WHERE default_next_month=1
UNION ALL SELECT 'high customers',COUNT_BIG(*),4922 FROM dbo.vw_pbi_customer WHERE monitoring_segment='High Monitoring Priority'
UNION ALL SELECT 'high defaults',COUNT_BIG(*),2990 FROM dbo.vw_pbi_customer c JOIN dbo.fact_payment_outcome o ON c.customer_id=o.customer_id WHERE c.monitoring_segment='High Monitoring Priority' AND o.default_next_month=1
UNION ALL SELECT 'medium customers',COUNT_BIG(*),8625 FROM dbo.vw_pbi_customer WHERE monitoring_segment='Medium Monitoring Priority'
UNION ALL SELECT 'medium defaults',COUNT_BIG(*),1733 FROM dbo.vw_pbi_customer c JOIN dbo.fact_payment_outcome o ON c.customer_id=o.customer_id WHERE c.monitoring_segment='Medium Monitoring Priority' AND o.default_next_month=1
UNION ALL SELECT 'low customers',COUNT_BIG(*),16453 FROM dbo.vw_pbi_customer WHERE monitoring_segment='Low Monitoring Priority'
UNION ALL SELECT 'low defaults',COUNT_BIG(*),1913 FROM dbo.vw_pbi_customer c JOIN dbo.fact_payment_outcome o ON c.customer_id=o.customer_id WHERE c.monitoring_segment='Low Monitoring Priority' AND o.default_next_month=1
UNION ALL SELECT 'September positive PAY',COUNT_BIG(*),6818 FROM dbo.vw_pbi_monthly WHERE reporting_month='20050901' AND raw_repayment_status>0
UNION ALL SELECT 'transition rows',COUNT_BIG(*),150000 FROM dbo.vw_pbi_transitions
UNION ALL SELECT 'warning rows',COUNT_BIG(*),240000 FROM dbo.vw_pbi_warning_detail
UNION ALL SELECT 'warning duplicate keys',COUNT_BIG(*),0 FROM (SELECT customer_id,indicator FROM dbo.vw_pbi_warning_detail GROUP BY customer_id,indicator HAVING COUNT_BIG(*)>1) d;
