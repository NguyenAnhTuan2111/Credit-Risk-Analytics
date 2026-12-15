# Validation summary

## Dataset and transformation

The audit of the input used for transformation recorded 30,000 rows and 25 columns, no missing values, no exact duplicate rows and no duplicate customer IDs. EDUCATION contains 345 rows and MARRIAGE 54 rows with codes outside the documented categories. These records were retained and mapped to Other/Unknown where applicable.

Transformation checks confirmed 30,000 customer IDs, six months per customer and 180,000 unique customer-month rows. The totals before and after transformation matched at 8,095,850,136 TWD for bills and 949,541,777 TWD for payments. The target remained at customer grain, with 6,636 positive outcomes.

## SQL and Python

SQL import validation passed row-count, primary-key, foreign-key, reconciliation and six-month checks. Transition validation recorded 150,000 transitions across five consecutive month pairs. Independent Python recomputation matched SQL risk features, flags, segments and indicator aggregates on the available dataset.

## SQL and DAX

On the saved Power BI semantic model, a live read-only comparison against SQL completed with **2,295 comparisons and zero mismatches**. All five month pairs had 30,000 transitions. Among 720 matrix cells, 429 zero rates with valid denominators and 84 BLANK cells with undefined denominators were verified. These checks validate calculations rather than report interactions.

## Limitations

The data describe a Taiwan credit-card portfolio in 2005. Monitoring priorities and warning indicators are illustrative, retrospective associations and have not been validated as prospective predictive scores. Raw PAY codes are not official DPD buckets. Bill-to-limit is a proxy and payment-to-bill is not a recovery rate. Missing-history and zero-limit synthetic edge cases remain open. The Power BI Reset can change the High-priority KPI filter, drill-through can conflict with an earlier customer selection, and the requested matrix heatmap and no-customer guard remain incomplete. The report is not production-ready.
