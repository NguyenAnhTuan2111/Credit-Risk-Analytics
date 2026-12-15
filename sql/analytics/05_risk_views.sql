CREATE OR ALTER VIEW dbo.vw_customer_risk_features AS
WITH history AS (
 SELECT customer_id,reporting_month,credit_limit,bill_amount,payment_amount,raw_repayment_status,
   CASE WHEN credit_limit>0 THEN CAST(bill_amount AS DECIMAL(28,8))/NULLIF(CAST(credit_limit AS DECIMAL(28,8)),0) END AS ratio
 FROM dbo.fact_monthly_credit_card WHERE reporting_month BETWEEN '20050401' AND '20050901'
), positive AS (
 SELECT customer_id,reporting_month,DATEADD(month,-CAST(ROW_NUMBER() OVER(PARTITION BY customer_id ORDER BY reporting_month) AS INT),reporting_month) grp
 FROM history WHERE raw_repayment_status>0
), streaks AS (
 SELECT customer_id,MAX(streak_length) longest_positive_streak FROM
 (SELECT customer_id,grp,COUNT_BIG(*) streak_length FROM positive GROUP BY customer_id,grp) s GROUP BY customer_id
), totals AS (
 SELECT customer_id,COUNT_BIG(*) observed_months,COUNT(ratio) valid_ratio_months,
   SUM(CAST(CASE WHEN raw_repayment_status>0 THEN 1 ELSE 0 END AS BIGINT)) positive_pay_months,
   MAX(CASE WHEN raw_repayment_status>0 THEN raw_repayment_status END) maximum_positive_pay_code,
   AVG(ratio) average_bill_to_limit_ratio
 FROM history GROUP BY customer_id
)
SELECT c.customer_id, COALESCE(t.observed_months,0) observed_months, COALESCE(t.valid_ratio_months,0) valid_ratio_months,
 s.credit_limit,s.raw_repayment_status latest_pay_code,t.positive_pay_months,
 CASE WHEN t.customer_id IS NOT NULL THEN COALESCE(st.longest_positive_streak,CONVERT(BIGINT,0)) END longest_positive_streak,
 t.maximum_positive_pay_code,s.bill_amount latest_bill_amount,s.payment_amount latest_payment_amount,
 s.ratio latest_bill_to_limit_ratio,t.average_bill_to_limit_ratio,
 s.ratio-a.ratio bill_to_limit_change_april_to_september,
 CASE WHEN aug.customer_id IS NULL OR s.customer_id IS NULL THEN NULL WHEN aug.raw_repayment_status<=0 AND s.raw_repayment_status>0 THEN 1 ELSE 0 END recent_positive_pay_entry_flag,
 CASE WHEN s.customer_id IS NULL THEN NULL WHEN s.payment_amount=0 AND s.bill_amount>0 THEN 1 ELSE 0 END recent_zero_payment_flag,
 CASE WHEN aug.customer_id IS NULL OR s.customer_id IS NULL THEN NULL WHEN aug.raw_repayment_status>0 AND s.raw_repayment_status>aug.raw_repayment_status THEN 1 ELSE 0 END recent_positive_code_increase_flag
FROM dbo.dim_customer c LEFT JOIN totals t ON t.customer_id=c.customer_id
LEFT JOIN streaks st ON st.customer_id=c.customer_id
LEFT JOIN history s ON s.customer_id=c.customer_id AND s.reporting_month='20050901'
LEFT JOIN history a ON a.customer_id=c.customer_id AND a.reporting_month='20050401'
LEFT JOIN history aug ON aug.customer_id=c.customer_id AND aug.reporting_month='20050801';
GO
CREATE OR ALTER VIEW dbo.vw_customer_warning_flags AS
SELECT customer_id,
 CASE WHEN observed_months<>6 THEN NULL WHEN positive_pay_months>=3 THEN 1 ELSE 0 END persistent_positive_pay,
 CASE WHEN observed_months<>6 THEN NULL WHEN longest_positive_streak>=2 THEN 1 ELSE 0 END consecutive_positive_pay,
 CASE WHEN latest_pay_code IS NULL THEN NULL WHEN latest_pay_code>=2 THEN 1 ELSE 0 END elevated_latest_pay,
 CASE WHEN credit_limit IS NULL OR credit_limit<=0 OR latest_bill_amount IS NULL THEN NULL WHEN CAST(latest_bill_amount AS DECIMAL(38,0))*10 > CAST(credit_limit AS DECIMAL(38,0))*9 THEN 1 ELSE 0 END high_bill_to_limit,
 CASE WHEN credit_limit IS NULL OR credit_limit<=0 OR latest_bill_amount IS NULL THEN NULL WHEN latest_bill_amount>credit_limit THEN 1 ELSE 0 END above_limit_bill,
 recent_positive_pay_entry_flag recent_positive_pay_entry,
 recent_positive_code_increase_flag recent_positive_code_increase,
 recent_zero_payment_flag zero_payment_positive_bill
FROM dbo.vw_customer_risk_features;
GO
CREATE OR ALTER VIEW dbo.vw_customer_risk_segments AS
SELECT f.customer_id,
 CASE WHEN f.observed_months<>6 OR f.valid_ratio_months<>6 OR f.latest_pay_code IS NULL OR f.recent_positive_pay_entry_flag IS NULL OR f.recent_zero_payment_flag IS NULL OR f.recent_positive_code_increase_flag IS NULL THEN 'Unknown/Insufficient Data'
      WHEN w.elevated_latest_pay=1 OR w.persistent_positive_pay=1 THEN 'High Monitoring Priority'
      WHEN w.consecutive_positive_pay=1 OR w.recent_positive_pay_entry=1 OR w.recent_positive_code_increase=1 OR w.high_bill_to_limit=1 OR w.zero_payment_positive_bill=1 THEN 'Medium Monitoring Priority'
      ELSE 'Low Monitoring Priority' END AS monitoring_segment,
 CASE WHEN f.observed_months<>6 OR f.valid_ratio_months<>6 OR f.latest_pay_code IS NULL OR f.recent_positive_pay_entry_flag IS NULL OR f.recent_zero_payment_flag IS NULL OR f.recent_positive_code_increase_flag IS NULL THEN 'Insufficient history or valid limit'
      WHEN w.elevated_latest_pay=1 THEN 'Latest PAY >= 2'
      WHEN w.persistent_positive_pay=1 THEN 'PAY positive in >= 3 months'
      WHEN w.consecutive_positive_pay=1 THEN 'Positive streak >= 2 months'
      WHEN w.recent_positive_pay_entry=1 THEN 'Recent positive PAY entry'
      WHEN w.recent_positive_code_increase=1 THEN 'Recent positive code increase'
      WHEN w.high_bill_to_limit=1 THEN 'Latest bill/limit > 90%'
      WHEN w.zero_payment_positive_bill=1 THEN 'Zero payment and positive bill'
      ELSE 'No priority rule triggered' END AS segment_reason
FROM dbo.vw_customer_risk_features f JOIN dbo.vw_customer_warning_flags w ON f.customer_id=w.customer_id;
GO
CREATE OR ALTER VIEW dbo.vw_risk_segment_outcomes AS
WITH overall AS (SELECT COUNT_BIG(default_next_month) known_outcomes, SUM(CAST(default_next_month AS BIGINT)) defaults FROM dbo.fact_payment_outcome),
seg AS (SELECT s.monitoring_segment,COUNT_BIG(*) customers,COUNT_BIG(o.default_next_month) known_outcomes,SUM(CAST(o.default_next_month AS BIGINT)) defaults
 FROM dbo.vw_customer_risk_segments s LEFT JOIN dbo.fact_payment_outcome o ON o.customer_id=s.customer_id GROUP BY s.monitoring_segment)
SELECT seg.monitoring_segment,seg.customers,
 CAST(seg.customers AS DECIMAL(28,10))/NULLIF(SUM(seg.customers) OVER(),0) customer_share,
 seg.known_outcomes,seg.customers-seg.known_outcomes missing_outcomes,seg.defaults,
 CAST(seg.defaults AS DECIMAL(28,10))/NULLIF(seg.known_outcomes,0) default_rate,
 (CAST(seg.defaults AS DECIMAL(28,10))/NULLIF(seg.known_outcomes,0))/NULLIF(CAST(overall.defaults AS DECIMAL(28,10))/NULLIF(overall.known_outcomes,0),0) default_rate_lift
FROM seg CROSS JOIN overall;
GO
CREATE OR ALTER VIEW dbo.vw_warning_indicator_outcomes AS
WITH flags AS (
 SELECT w.customer_id,v.indicator,v.flag_value FROM dbo.vw_customer_warning_flags w
 CROSS APPLY (VALUES ('persistent_positive_pay',w.persistent_positive_pay),('consecutive_positive_pay',w.consecutive_positive_pay),('elevated_latest_pay',w.elevated_latest_pay),('high_bill_to_limit',w.high_bill_to_limit),('above_limit_bill',w.above_limit_bill),('recent_positive_pay_entry',w.recent_positive_pay_entry),('recent_positive_code_increase',w.recent_positive_code_increase),('zero_payment_positive_bill',w.zero_payment_positive_bill)) v(indicator,flag_value)
), aggregated AS (
 SELECT indicator,COUNT_BIG(*) customers,
 SUM(CAST(CASE WHEN flag_value=1 THEN 1 ELSE 0 END AS BIGINT)) flagged,
 SUM(CAST(CASE WHEN flag_value=0 THEN 1 ELSE 0 END AS BIGINT)) unflagged,
 SUM(CAST(CASE WHEN flag_value IS NULL THEN 1 ELSE 0 END AS BIGINT)) unknown_flags,
 SUM(CAST(CASE WHEN flag_value=1 AND o.default_next_month IS NOT NULL THEN 1 ELSE 0 END AS BIGINT)) flagged_known_outcomes,
 SUM(CAST(CASE WHEN flag_value=0 AND o.default_next_month IS NOT NULL THEN 1 ELSE 0 END AS BIGINT)) unflagged_known_outcomes,
 SUM(CAST(CASE WHEN flag_value=1 AND o.default_next_month=1 THEN 1 ELSE 0 END AS BIGINT)) flagged_defaults,
 SUM(CAST(CASE WHEN flag_value=0 AND o.default_next_month=1 THEN 1 ELSE 0 END AS BIGINT)) unflagged_defaults
 FROM flags f LEFT JOIN dbo.fact_payment_outcome o ON o.customer_id=f.customer_id GROUP BY indicator
), overall AS (SELECT SUM(CAST(default_next_month AS BIGINT)) defaults FROM dbo.fact_payment_outcome)
SELECT a.*, CAST(flagged AS DECIMAL(28,10))/NULLIF(flagged+unflagged,0) flag_coverage,
 CAST(flagged_defaults AS DECIMAL(28,10))/NULLIF(flagged_known_outcomes,0) flagged_default_rate,
 CAST(unflagged_defaults AS DECIMAL(28,10))/NULLIF(unflagged_known_outcomes,0) unflagged_default_rate,
 CAST(flagged_defaults AS DECIMAL(28,10))/NULLIF(o.defaults,0) default_capture_rate
FROM aggregated a CROSS JOIN overall o;
