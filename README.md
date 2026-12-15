# Credit Card Portfolio Risk & Repayment Behavior Analysis

## Project Overview

An analytical portfolio project for monitoring a historical credit-card portfolio. It combines a reproducible data transformation, a SQL Server dimensional model, T-SQL analytical views and a four-page Power BI report. This is an independent demonstration with no affiliation to TPBank.

## Business Problem

Credit analysts need to understand portfolio composition, repayment behavior and concentrations of observed default outcomes while keeping customer-level snapshots separate from monthly activity.

## Project Objectives

- Build traceable customer and monthly analytical datasets from the original source.
- Analyze portfolio limits, bill and payment behavior, repayment-status transitions and illustrative monitoring rules.
- Document assumptions and validate grain and calculations for an interactive report.

## Dataset

The UCI **Default of Credit Card Clients** dataset contains 30,000 client records from Taiwan, six months of history from April to September 2005 and a subsequent observed default outcome. The original file is `default of credit card clients.xls`. UCI licenses it under CC BY 4.0. Raw data and generated CSVs are excluded from Git. [UCI dataset](https://archive.ics.uci.edu/dataset/350/defaultofcreditcardclients)

## Tech Stack

SQL Server 2022 and T-SQL, Python with pandas and matplotlib, Power BI Desktop with PBIP/PBIR and TMDL, Power Query and DAX. The SQL scripts use Windows PowerShell and Windows Authentication.

## Data Pipeline & Architecture

UCI XLS → Python audit and wide-to-long transformation → processed CSVs → staged transactional SQL Server import → SQL analytics views → Power Query and DAX semantic model → Power BI report. Import transactionally replaces the analytical table contents, so use a dedicated development database. The transformation preserves the raw XLS.

## Dimensional Data Model

`dim_customer` has one row per customer. `dim_month` has one row per reporting month. `fact_monthly_credit_card` has one row per customer and month. `fact_payment_outcome` has one outcome per customer. Dimensions filter the relevant facts. Outcome remains at customer grain, and credit limit is a snapshot that must not be summed across months. See the [data model](docs/data_model.md).

## Key Analytics Modules

1. **Portfolio and utilization proxy** — snapshot limits, monthly bills and bill-to-limit distributions.
2. **Repayment behavior** — payment distribution, zero-payment share and bill/payment comparisons.
3. **Repayment status transitions** — positive PAY frequency and five consecutive month-pair matrices using SQL window functions. Raw codes remain distinct and are not official DPD buckets.
4. **Risk monitoring and early warning** — illustrative Low, Medium and High priorities and eight experimental warning indicators based on historical observations.

## Power BI Dashboard

The following are **draft screenshots**. They include Desktop editing panes and predate the latest band sorting changes. They are not final interaction acceptance evidence.

**Portfolio Overview** shows snapshot limits, bill/payment trends, bands and zero-payment share.

![Draft Portfolio Overview](reports/dashboard_screenshots/01_portfolio_overview.png)

**Repayment & Delinquency** presents positive PAY patterns and a raw-code transition matrix.

![Draft Repayment and Delinquency](reports/dashboard_screenshots/02_repayment_delinquency.png)

**Risk Monitoring & Early Warning** compares priorities, outcomes and warning coverage.

![Draft Risk Monitoring](reports/dashboard_screenshots/03_risk_monitoring.png)

**Customer Details** separates historical behavior, warning flags and the observed subsequent outcome.

![Draft Customer Details](reports/dashboard_screenshots/04_customer_details.png)

## Key Findings

The overall observed default rate was **22.12%**. The High monitoring priority group contained **4,922 customers**, approximately **16.41%** of the portfolio. Its observed default rate was approximately **60.75%**, default capture approximately **45.06%**, and lift versus the portfolio approximately **2.75×**. See the [validation summary](reports/validation_summary.md).

These are retrospective associations in the same historical dataset. They do not establish prospective predictive performance or realized business impact. Monitoring rules are illustrative rather than bank policy or validated predictive scores.

## SQL & Python Validation

Recorded SQL import checks passed for **30,000 customers**, **180,000 customer-month records**, **30,000 outcomes** and **6,636 positive outcomes**. Transition validation recorded **150,000 transitions** across five month pairs. Python independently recomputed risk features and warning results from processed CSVs. See the [validation summary](reports/validation_summary.md).

The saved model passed **2,295 SQL/DAX comparisons with zero mismatches**, including transition cells and warning contexts. Desktop interaction testing identified separate Reset and drill-through defects.

## How to Reproduce

Run the following in Windows PowerShell from the project root. SQL Server must be available and the Windows account needs permission to create the `CreditRiskAnalytics` database, tables and views. Use a dedicated development instance. The import script creates the database if absent and transactionally replaces the analytical table contents.

1. Download the original XLS from the [official UCI dataset page](https://archive.ics.uci.edu/dataset/350/defaultofcreditcardclients) and place it at `data/raw/default of credit card clients.xls`.
2. Create a Python environment. The original environment used Python 3.13.

   ```powershell
   py -3.13 -m venv .venv
   .\.venv\Scripts\python.exe -m pip install -r requirements.txt
   .\.venv\Scripts\python.exe python\audit_dataset.py
   .\.venv\Scripts\python.exe python\transform_dataset.py
   ```

   Both Python scripts accept `--input` for another source path. The transformation also accepts `--output-dir` and `--report`. The SQL import expects CSVs in `data/processed`.

3. Set the server name and run the import and analytics scripts in dependency order.

   ```powershell
   $SqlServer = 'localhost'  # replace with your SQL Server instance
   powershell -NoProfile -ExecutionPolicy Bypass -File sql\import.ps1 -Server $SqlServer
   powershell -NoProfile -ExecutionPolicy Bypass -File sql\analytics\run.ps1 -Server $SqlServer
   powershell -NoProfile -ExecutionPolicy Bypass -File sql\analytics\run_delinquency.ps1 -Server $SqlServer
   powershell -NoProfile -ExecutionPolicy Bypass -File sql\analytics\run_risk.ps1 -Server $SqlServer
   .\.venv\Scripts\python.exe python\risk_analysis.py
   powershell -NoProfile -ExecutionPolicy Bypass -File sql\analytics\run_powerbi_sources.ps1 -Server $SqlServer
   ```

   These scripts create or alter views and may regenerate validation reports and processed exports. Review them before using an existing database. They use Windows integrated authentication and trust the local SQL Server certificate. Configure security appropriately for your environment.

4. Open `powerbi/CreditRiskAnalytics.pbip` in a Power BI Desktop version supporting the project schemas. The Microsoft Store build used for the latest Desktop checks was 2.161.732.0. Keep its adjacent Report and SemanticModel folders together. Power Query currently points to `localhost` and `CreditRiskAnalytics`; update the source for your instance, set credentials in Data source settings, apply changes and refresh. The local cache is excluded from Git, so a fresh clone requires a successful refresh.
5. Review the [validation summary](reports/validation_summary.md). To check PBIR references offline, install separate validator dependencies with `.\.venv\Scripts\python.exe -m pip install jsonschema referencing`, then run `.\.venv\Scripts\python.exe powerbi\validate_native.py --offline`. This does not validate Microsoft schemas. Live SQL/DAX comparison requires a compatible ADOMD client and the current Desktop model port.

## Limitations

- This is a historical research sample, not a current bank portfolio. Outcomes are observed labels, not forecasts.
- Bill-to-limit is a proxy, and payment-to-bill is not a recovery rate. Negative and zero bills are retained.
- PAY codes are preserved without converting ambiguous codes into official DPD categories. Warning flags are experimental.
- Synthetic missing-history and zero-limit edge cases remain an open validation backlog.
- Reset scope, heatmap, customer no-selection behavior and final visual interaction acceptance remain open.

## Project Status

Data transformation, SQL analytical views, rule-based monitoring and a four-page native Power BI report are implemented. The model passed SQL/DAX regression. The report is **not production-ready or finally accepted**: Reset changes High-priority KPI filters, drill-through can conflict with an earlier customer selection, and the heatmap and final interaction acceptance remain incomplete.

## Data Source & Attribution

Yeh, I. (2009). *Default of Credit Card Clients* [Dataset]. UCI Machine Learning Repository. DOI: [10.24432/C55S3H](https://doi.org/10.24432/C55S3H). Dataset license: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Dataset terms are separate from the project's code license.
