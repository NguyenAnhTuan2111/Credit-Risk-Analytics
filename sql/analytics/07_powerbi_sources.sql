CREATE OR ALTER VIEW dbo.vw_pbi_customer AS
SELECT c.customer_id,c.sex_code,c.education_code,c.marriage_code,c.age,c.sex_group,c.education_group,c.marriage_group,
 f.credit_limit,f.latest_pay_code,f.positive_pay_months,f.longest_positive_streak,f.maximum_positive_pay_code,
 f.latest_bill_amount,f.latest_payment_amount,f.latest_bill_to_limit_ratio,f.average_bill_to_limit_ratio,
 f.bill_to_limit_change_april_to_september,s.monitoring_segment,s.segment_reason,
 CASE s.monitoring_segment WHEN 'Low Monitoring Priority' THEN 1 WHEN 'Medium Monitoring Priority' THEN 2 WHEN 'High Monitoring Priority' THEN 3 ELSE 4 END AS segment_order
FROM dbo.dim_customer c
LEFT JOIN dbo.vw_customer_risk_features f ON f.customer_id=c.customer_id
LEFT JOIN dbo.vw_customer_risk_segments s ON s.customer_id=c.customer_id;
GO
CREATE OR ALTER VIEW dbo.vw_pbi_warning_detail AS
SELECT w.customer_id,v.indicator,v.flag_value
FROM dbo.vw_customer_warning_flags w
CROSS APPLY (VALUES ('Persistent Positive PAY',w.persistent_positive_pay),('Consecutive Positive PAY',w.consecutive_positive_pay),('Elevated Latest PAY',w.elevated_latest_pay),('High Bill-to-Limit',w.high_bill_to_limit),('Above-Limit Bill',w.above_limit_bill),('Recent Positive PAY Entry',w.recent_positive_pay_entry),('Recent Positive Code Increase',w.recent_positive_code_increase),('Zero Payment with Positive Bill',w.zero_payment_positive_bill)) v(indicator,flag_value);
GO
CREATE OR ALTER VIEW dbo.vw_pbi_monthly AS
SELECT m.*,f.raw_repayment_status FROM dbo.vw_monthly_customer_metrics m
JOIN dbo.fact_monthly_credit_card f ON f.customer_id=m.customer_id AND f.reporting_month=m.reporting_month;
GO
CREATE OR ALTER VIEW dbo.vw_pbi_month_pair AS
SELECT DISTINCT previous_month,current_month,
 CONVERT(char(7),previous_month,126)+' to '+CONVERT(char(7),current_month,126) AS month_pair
FROM dbo.vw_pay_transitions;
GO
CREATE OR ALTER VIEW dbo.vw_pbi_transitions AS
SELECT t.*,CONVERT(char(7),previous_month,126)+' to '+CONVERT(char(7),current_month,126) AS month_pair,
 CASE WHEN previous_pay_code>0 AND current_pay_code>0 THEN 'Positive to Positive'
 WHEN previous_pay_code>0 AND current_pay_code<=0 THEN 'Positive to Non-positive'
 WHEN previous_pay_code<=0 AND current_pay_code>0 THEN 'Non-positive to Positive'
 ELSE 'Non-positive to Non-positive' END AS pay_sign_transition
FROM dbo.vw_pay_transitions t;
GO
CREATE OR ALTER VIEW dbo.vw_pbi_pay_code AS
SELECT CONVERT(BIGINT,v.pay_code) AS pay_code FROM (VALUES (-2),(-1),(0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) v(pay_code);
