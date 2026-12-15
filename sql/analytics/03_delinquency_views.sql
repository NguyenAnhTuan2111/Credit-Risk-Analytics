CREATE OR ALTER VIEW dbo.vw_pay_status_monthly_distribution AS
WITH counts AS (
    SELECT reporting_month, raw_repayment_status, COUNT_BIG(*) AS customer_count
    FROM dbo.fact_monthly_credit_card GROUP BY reporting_month, raw_repayment_status
)
SELECT reporting_month, raw_repayment_status, customer_count,
       CAST(customer_count AS DECIMAL(28,10)) / NULLIF(SUM(customer_count) OVER (PARTITION BY reporting_month),0) AS customer_share
FROM counts;
GO
CREATE OR ALTER VIEW dbo.vw_pay_positive_monthly AS
WITH monthly AS (
    SELECT reporting_month, COUNT_BIG(*) AS customer_month_count,
           SUM(CAST(CASE WHEN raw_repayment_status > 0 THEN 1 ELSE 0 END AS BIGINT)) AS positive_pay_customers
    FROM dbo.fact_monthly_credit_card GROUP BY reporting_month
)
SELECT *, CAST(positive_pay_customers AS DECIMAL(28,10))/NULLIF(customer_month_count,0) AS positive_pay_share
FROM monthly;
GO
CREATE OR ALTER VIEW dbo.vw_customer_pay_summary AS
WITH positive_months AS (
    SELECT customer_id, reporting_month,
      DATEADD(month, -CAST(ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY reporting_month) AS INT), reporting_month) AS streak_group
    FROM dbo.fact_monthly_credit_card WHERE raw_repayment_status > 0
), streaks AS (
    SELECT customer_id, streak_group, COUNT_BIG(*) AS streak_months
    FROM positive_months GROUP BY customer_id, streak_group
), longest AS (
    SELECT customer_id, MAX(streak_months) AS longest_positive_streak FROM streaks GROUP BY customer_id
), summary AS (
    SELECT customer_id, COUNT_BIG(*) AS observed_months,
      SUM(CAST(CASE WHEN raw_repayment_status>0 THEN 1 ELSE 0 END AS BIGINT)) AS positive_pay_months,
      MAX(raw_repayment_status) AS maximum_raw_pay_code,
      MAX(CASE WHEN raw_repayment_status>0 THEN raw_repayment_status END) AS maximum_positive_pay_code
    FROM dbo.fact_monthly_credit_card GROUP BY customer_id
)
SELECT s.customer_id, s.observed_months, s.positive_pay_months,
       COALESCE(l.longest_positive_streak, CONVERT(BIGINT,0)) AS longest_positive_streak,
       s.maximum_raw_pay_code, s.maximum_positive_pay_code
FROM summary s LEFT JOIN longest l ON s.customer_id=l.customer_id;
GO
CREATE OR ALTER VIEW dbo.vw_pay_transitions AS
WITH ordered AS (
    SELECT customer_id, reporting_month AS current_month, raw_repayment_status AS current_pay_code,
      LAG(reporting_month) OVER (PARTITION BY customer_id ORDER BY reporting_month) AS previous_month,
      LAG(raw_repayment_status) OVER (PARTITION BY customer_id ORDER BY reporting_month) AS previous_pay_code
    FROM dbo.fact_monthly_credit_card
)
SELECT customer_id, previous_month, current_month, previous_pay_code, current_pay_code,
  CASE WHEN previous_pay_code>0 AND current_pay_code>0 THEN
      CASE WHEN current_pay_code>previous_pay_code THEN 'Increase'
           WHEN current_pay_code<previous_pay_code THEN 'Decrease' ELSE 'Unchanged' END
      ELSE 'Not comparable (both must be positive)' END AS positive_code_change
FROM ordered WHERE previous_month IS NOT NULL AND DATEADD(month,1,previous_month)=current_month;
GO
CREATE OR ALTER VIEW dbo.vw_pay_transition_matrix AS
WITH cells AS (
    SELECT previous_month, current_month, previous_pay_code, current_pay_code, COUNT_BIG(*) AS customer_count
    FROM dbo.vw_pay_transitions GROUP BY previous_month, current_month, previous_pay_code, current_pay_code
), totals AS (
    SELECT *, SUM(customer_count) OVER (PARTITION BY previous_month,current_month,previous_pay_code) AS source_customer_count
    FROM cells
)
SELECT *, CAST(customer_count AS DECIMAL(28,10))/NULLIF(source_customer_count,0) AS transition_rate
FROM totals;
GO
CREATE OR ALTER VIEW dbo.vw_positive_pay_transition_summary AS
SELECT previous_month, current_month, COUNT_BIG(*) AS total_transitions,
  SUM(CAST(CASE WHEN positive_code_change='Increase' THEN 1 ELSE 0 END AS BIGINT)) AS positive_code_increase,
  SUM(CAST(CASE WHEN positive_code_change='Decrease' THEN 1 ELSE 0 END AS BIGINT)) AS positive_code_decrease,
  SUM(CAST(CASE WHEN positive_code_change='Unchanged' THEN 1 ELSE 0 END AS BIGINT)) AS positive_code_unchanged,
  SUM(CAST(CASE WHEN positive_code_change='Not comparable (both must be positive)' THEN 1 ELSE 0 END AS BIGINT)) AS not_comparable
FROM dbo.vw_pay_transitions GROUP BY previous_month,current_month;
