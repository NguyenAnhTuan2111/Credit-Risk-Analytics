"""Recompute CP06 independently from CP02 CSVs and compare SQL exports."""
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data/processed"
REPORTS = ROOT / "reports"
FIGURES = REPORTS / "figures"
FLAGS = ["persistent_positive_pay", "consecutive_positive_pay", "elevated_latest_pay", "high_bill_to_limit", "above_limit_bill", "recent_positive_pay_entry", "recent_positive_code_increase", "zero_payment_positive_bill"]


def table(frame):
    frame = frame.copy().fillna("NULL")
    lines = ["| " + " | ".join(map(str, frame.columns)) + " |", "| " + " | ".join(["---"] * len(frame.columns)) + " |"]
    for row in frame.itertuples(index=False, name=None):
        lines.append("| " + " | ".join(str(x) for x in row) + " |")
    return "\n".join(lines)


def main():
    monthly = pd.read_csv(DATA / "fact_monthly_credit_card.csv", parse_dates=["reporting_month"])
    customers = pd.read_csv(DATA / "dim_customer.csv")[["customer_id"]]
    source_outcome = pd.read_csv(DATA / "fact_payment_outcome.csv").sort_values("customer_id").reset_index(drop=True)
    sql_outcome = pd.read_csv(DATA / "risk_sql_outcomes.csv").sort_values("customer_id").reset_index(drop=True)
    if not source_outcome.equals(sql_outcome):
        raise ValueError("SQL outcome differs from CP02 CSV")
    months = pd.date_range("2005-04-01", "2005-09-01", freq="MS")
    m = monthly[monthly.reporting_month.isin(months)].copy()
    if customers.customer_id.duplicated().any() or m.duplicated(["customer_id", "reporting_month"]).any():
        raise ValueError("Duplicate customer or customer-month")
    fields = ["credit_limit", "bill_amount", "payment_amount", "raw_repayment_status"]
    pivots = {col: m.pivot(index="customer_id", columns="reporting_month", values=col).reindex(index=customers.customer_id, columns=months) for col in fields}
    pay, limit, bill, payment = (pivots[x] for x in ("raw_repayment_status", "credit_limit", "bill_amount", "payment_amount"))
    # CP02 has complete data; refuse to silently impute any missing value in independent validation.
    if any(x.isna().any().any() for x in pivots.values()):
        raise ValueError("Incomplete history: independent comparison requires explicit NULL handling")
    positive = pay.gt(0)
    run = np.zeros(len(customers), dtype=np.int64)
    longest = run.copy()
    for col in months:
        run = np.where(positive[col].to_numpy(), run + 1, 0)
        longest = np.maximum(longest, run)
    ratio = bill.div(limit.where(limit.gt(0)))
    idx = customers.customer_id.to_numpy()
    py = pd.DataFrame({"customer_id": idx, "observed_months": pay.notna().sum(axis=1).to_numpy(),
        "valid_ratio_months": ratio.notna().sum(axis=1).to_numpy(), "credit_limit": limit[months[-1]].to_numpy(),
        "latest_pay_code": pay[months[-1]].to_numpy(), "positive_pay_months": positive.sum(axis=1).to_numpy(),
        "longest_positive_streak": longest, "maximum_positive_pay_code": pay.where(positive).max(axis=1).to_numpy(),
        "latest_bill_amount": bill[months[-1]].to_numpy(), "latest_payment_amount": payment[months[-1]].to_numpy(),
        "latest_bill_to_limit_ratio": ratio[months[-1]].to_numpy(), "average_bill_to_limit_ratio": ratio.mean(axis=1).to_numpy(),
        "bill_to_limit_change_april_to_september": (ratio[months[-1]]-ratio[months[0]]).to_numpy(),
        "recent_positive_pay_entry_flag": (pay[months[-2]].le(0) & pay[months[-1]].gt(0)).astype(int).to_numpy(),
        "recent_zero_payment_flag": (payment[months[-1]].eq(0) & bill[months[-1]].gt(0)).astype(int).to_numpy(),
        "recent_positive_code_increase_flag": (pay[months[-2]].gt(0) & pay[months[-1]].gt(pay[months[-2]])).astype(int).to_numpy()})
    sql = pd.read_csv(DATA / "risk_sql_features.csv")
    if not py.customer_id.equals(sql.customer_id) or len(py) != 30000:
        raise ValueError("Feature customer IDs/count differ")
    comparisons = []
    for col in py.columns.drop("customer_id"):
        a, b = py[col].to_numpy(dtype=float), sql[col].to_numpy(dtype=float)
        mismatch = int((~np.isclose(a, b, rtol=0, atol=2e-9, equal_nan=True)).sum())
        comparisons.append((col, mismatch))
    if any(n for _, n in comparisons):
        raise ValueError(f"SQL/Python feature differences: {comparisons}")
    f = pd.DataFrame({"customer_id": idx})
    f["persistent_positive_pay"] = (py.positive_pay_months >= 3).astype(int)
    f["consecutive_positive_pay"] = (py.longest_positive_streak >= 2).astype(int)
    f["elevated_latest_pay"] = (py.latest_pay_code >= 2).astype(int)
    f["high_bill_to_limit"] = (py.latest_bill_amount * 10 > py.credit_limit * 9).astype(int)
    f["above_limit_bill"] = (py.latest_bill_amount > py.credit_limit).astype(int)
    f["recent_positive_pay_entry"] = py.recent_positive_pay_entry_flag
    f["recent_positive_code_increase"] = py.recent_positive_code_increase_flag
    f["zero_payment_positive_bill"] = py.recent_zero_payment_flag
    sql_flags = pd.read_csv(DATA / "risk_sql_flags.csv")
    if not f.equals(sql_flags[f.columns]):
        raise ValueError("SQL/Python warning flags differ")
    valid = (py.observed_months.eq(6) & py.valid_ratio_months.eq(6))
    high = f.elevated_latest_pay.eq(1) | f.persistent_positive_pay.eq(1)
    medium = f[["consecutive_positive_pay", "recent_positive_pay_entry", "recent_positive_code_increase", "high_bill_to_limit", "zero_payment_positive_bill"]].eq(1).any(axis=1)
    segment = np.select([~valid, high, medium], ["Unknown/Insufficient Data", "High Monitoring Priority", "Medium Monitoring Priority"], default="Low Monitoring Priority")
    sql_seg = pd.read_csv(DATA / "risk_sql_segments.csv")
    if not np.array_equal(idx, sql_seg.customer_id) or not np.array_equal(segment, sql_seg.monitoring_segment):
        raise ValueError("SQL/Python segment mismatch")
    if len(source_outcome) != 30000 or source_outcome.default_next_month.sum() != 6636:
        raise ValueError("Outcome counts mismatch")
    joined = f.merge(source_outcome, on="customer_id", validate="one_to_one")
    joined["monitoring_segment"] = segment
    seg = joined.groupby("monitoring_segment", as_index=False).agg(customers=("customer_id", "size"), defaults=("default_next_month", "sum"))
    seg["customer_share"] = seg.customers / len(joined)
    seg["default_rate"] = seg.defaults / seg.customers
    seg["default_rate_lift"] = seg.default_rate / joined.default_next_month.mean()
    sql_seg_out = pd.read_csv(DATA / "risk_sql_segment_outcomes.csv").set_index("monitoring_segment").sort_index()
    pseg = seg.set_index("monitoring_segment").sort_index()
    for col in ["customers", "defaults", "customer_share", "default_rate", "default_rate_lift"]:
        if not np.allclose(pseg[col], sql_seg_out.loc[pseg.index, col], rtol=0, atol=1e-6):
            raise ValueError(f"Segment aggregate differs: {col}")
    indicators = []
    total_defaults = int(joined.default_next_month.sum())
    for name in FLAGS:
        yes = joined[joined[name].eq(1)].default_next_month
        no = joined[joined[name].eq(0)].default_next_month
        indicators.append({"indicator": name, "flagged": len(yes), "coverage": len(yes)/len(joined), "flagged_defaults": int(yes.sum()),
            "flagged_default_rate": yes.mean(), "unflagged_default_rate": no.mean(), "default_capture_rate": yes.sum()/total_defaults})
    indicators = pd.DataFrame(indicators)
    sql_ind = pd.read_csv(DATA / "risk_sql_warning_outcomes.csv").set_index("indicator")
    for col, sqlcol in [("flagged", "flagged"), ("coverage", "flag_coverage"), ("flagged_defaults", "flagged_defaults"), ("flagged_default_rate", "flagged_default_rate"), ("unflagged_default_rate", "unflagged_default_rate"), ("default_capture_rate", "default_capture_rate")]:
        if not np.allclose(indicators.set_index("indicator")[col], sql_ind.loc[indicators.indicator, sqlcol], rtol=0, atol=1e-9, equal_nan=True):
            raise ValueError(f"Indicator aggregate differs: {col}")
    checks = pd.read_csv(DATA / "risk_sql_checks.csv")
    if not checks.result.eq("PASS").all():
        raise ValueError("SQL validation failed")
    FIGURES.mkdir(parents=True, exist_ok=True)
    plt.style.use("ggplot")
    fig, ax = plt.subplots(figsize=(8, 4.5)); ax.bar(seg.monitoring_segment.str.replace(" Monitoring Priority", "", regex=False), seg.default_rate*100, color="#356b88"); ax.set(ylabel="Observed default rate (%)", title="Historical default rate by monitoring priority"); fig.tight_layout(); fig.savefig(FIGURES / "segment_default_rate.png", dpi=160); plt.close(fig)
    fig, axes = plt.subplots(1, 2, figsize=(13, 5)); labels = indicators.indicator.str.replace("_", " ", regex=False); pos=np.arange(len(labels)); axes[0].barh(pos, indicators.coverage*100); axes[1].barh(pos, indicators.flagged_default_rate*100); axes[0].set_yticks(pos, labels); axes[1].set_yticks(pos, labels); axes[0].set_title("Flag coverage (%)"); axes[1].set_title("Observed default rate, flagged (%)"); axes[0].invert_yaxis(); axes[1].invert_yaxis(); fig.tight_layout(); fig.savefig(FIGURES / "warning_coverage_and_default_rate.png", dpi=160); plt.close(fig)
    overlap = joined[FLAGS].T.dot(joined[FLAGS]); overlap.index.name = "indicator"
    validation = ["# Risk segmentation validation", "", "- Source: CP02 processed CSV; SQL exports from CreditRiskAnalytics. 30,000 customers; 6,636 outcomes = 22.12%.", "- SQL checks: all PASS. SQL rules do not reference the outcome table or demographics before evaluation; textual dependency check covers the three upstream views.", "- Independent Python recomputes every listed feature, every flag, segments, segment aggregates and warning outcomes from CSV. Feature absolute tolerance 2e-9; aggregate tolerance 1e-9 except lift 1e-6 due to SQL decimal scale. NULL maximum-positive codes compared explicitly.", "- SQL and CSV outcomes match exactly. Both inputs currently have complete six-month history and positive denominators. Python intentionally stops on missing history: hypothetical NULL/zero-limit cases are not independently tested end-to-end.", "", "## SQL validation", "", table(checks), "", "## Feature comparison: mismatched customers", "", table(pd.DataFrame(comparisons, columns=["feature", "mismatches"])), "", "Flag and segment comparisons: exact match; segment and indicator aggregate comparisons: PASS.", "", "Commands: `powershell -NoProfile -ExecutionPolicy Bypass -File sql\\analytics\\run_risk.ps1`; `.\\.venv\\Scripts\\python.exe python\\risk_analysis.py`. Both must finish successfully."]
    (REPORTS / "risk_segmentation_validation.md").write_text("\n".join(validation)+"\n", encoding="utf-8")
    analysis = ["# Retrospective early warning analysis", "", "Rules were specified before evaluating target; this is an in-sample historical description, not predicted PD, a TPBank policy, or evidence of out-of-sample performance.", "", "## Segment outcomes", "", table(seg.round(6)), "", "## Indicator outcomes", "", table(indicators.round(6)), "", "## Pairwise flag overlap (customer counts)", "", table(overlap.reset_index()), "", "Coverage and captures overlap and cannot be summed. All outcomes are observed source labels; no causal or business-impact claim is implied.", "", "![Segment default rate](figures/segment_default_rate.png)", "", "![Warning coverage and default rate](figures/warning_coverage_and_default_rate.png)"]
    (REPORTS / "early_warning_analysis.md").write_text("\n".join(analysis)+"\n", encoding="utf-8")
    print("Independent Python/SQL validation passed; reports and charts written.")


if __name__ == "__main__":
    main()
