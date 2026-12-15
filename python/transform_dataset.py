"""Create reproducible customer and monthly tables from the original UCI XLS."""
import argparse
import hashlib
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
MAPPING = [("2005-09-01", "PAY_0", 1), ("2005-08-01", "PAY_2", 2),
           ("2005-07-01", "PAY_3", 3), ("2005-06-01", "PAY_4", 4),
           ("2005-05-01", "PAY_5", 5), ("2005-04-01", "PAY_6", 6)]
TARGET = "default payment next month"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, default=ROOT / "data/raw/default of credit card clients.xls")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "data/processed")
    parser.add_argument("--report", type=Path, default=ROOT / "reports/transformation_validation.md")
    args = parser.parse_args()
    source_hash = hashlib.sha256(args.input.read_bytes()).hexdigest()
    raw = pd.read_excel(args.input, header=1, engine="xlrd")
    required = ["ID", "LIMIT_BAL", "SEX", "EDUCATION", "MARRIAGE", "AGE", TARGET]
    required += [pay for _, pay, _ in MAPPING]
    required += [f"{prefix}{i}" for prefix in ("BILL_AMT", "PAY_AMT") for i in range(1, 7)]
    if raw.columns.duplicated().any() or set(required) - set(raw.columns):
        raise ValueError("Missing or duplicate input columns")
    if raw[required].isna().any().any() or raw["ID"].duplicated().any() or raw.empty:
        raise ValueError("Missing values, duplicate IDs or empty input require review")
    for col in required:
        values = pd.to_numeric(raw[col], errors="raise")
        if ((values % 1) != 0).any():
            raise ValueError(f"Non-integral input values in {col}")
        raw[col] = values.astype("int64")
    if not raw[TARGET].isin([0, 1]).all():
        raise ValueError("Target contains values other than 0 or 1")

    customers = raw[["ID", "SEX", "EDUCATION", "MARRIAGE", "AGE"]].rename(columns={
        "ID": "customer_id", "SEX": "sex_code", "EDUCATION": "education_code",
        "MARRIAGE": "marriage_code", "AGE": "age"}).copy()
    customers["sex_group"] = customers.sex_code.map({1: "Male", 2: "Female"}).fillna("Other/Unknown")
    customers["education_group"] = customers.education_code.map({1: "Graduate school", 2: "University", 3: "High school", 4: "Other/Unknown"}).fillna("Other/Unknown")
    customers["marriage_group"] = customers.marriage_code.map({1: "Married", 2: "Single", 3: "Other/Unknown"}).fillna("Other/Unknown")
    months = pd.DataFrame({"reporting_month": sorted(month for month, _, _ in MAPPING)})
    frames = []
    for month, pay, i in MAPPING:
        frame = raw[["ID", "LIMIT_BAL", f"BILL_AMT{i}", f"PAY_AMT{i}", pay]].copy()
        frame.columns = ["customer_id", "credit_limit", "bill_amount", "payment_amount", "raw_repayment_status"]
        frame.insert(1, "reporting_month", month)
        frames.append(frame)
    monthly = pd.concat(frames, ignore_index=True).sort_values(["customer_id", "reporting_month"], ignore_index=True)
    outcome = raw[["ID", TARGET]].rename(columns={"ID": "customer_id", TARGET: "default_next_month"}).copy()

    checks = []
    def check(name, ok, details):
        checks.append((name, bool(ok), str(details)))

    n = len(raw)
    check("Customer IDs preserved", set(raw.ID) == set(customers.customer_id) == set(monthly.customer_id) == set(outcome.customer_id), f"source={raw.ID.nunique():,}, customer={customers.customer_id.nunique():,}, monthly={monthly.customer_id.nunique():,}, outcome={outcome.customer_id.nunique():,}")
    check("Customer and outcome primary keys", customers.customer_id.is_unique and outcome.customer_id.is_unique, f"customer={len(customers):,}, outcome={len(outcome):,}")
    check("Customer-month primary key", not monthly.duplicated(["customer_id", "reporting_month"]).any(), f"duplicates={monthly.duplicated(['customer_id', 'reporting_month']).sum():,}")
    check("Six expected months for every customer", set(monthly.reporting_month) == set(months.reporting_month) and monthly.groupby("customer_id").reporting_month.nunique().eq(6).all(), f"months={', '.join(months.reporting_month)}")
    check("Customer-month count", len(monthly) == n * 6, f"actual={len(monthly):,}, expected={n * 6:,}")
    for field, prefix in [("bill_amount", "BILL_AMT"), ("payment_amount", "PAY_AMT")]:
        before = sum(int(raw[f"{prefix}{i}"].sum()) for i in range(1, 7))
        after = int(monthly[field].sum())
        check(f"Total {field}", before == after, f"source={before:,}, output={after:,}")
    source_index = raw.set_index("ID")
    for month, pay, i in MAPPING:
        part = monthly[monthly.reporting_month == month].set_index("customer_id").sort_index()
        original = source_index.sort_index()
        for output_col, source_col in [("credit_limit", "LIMIT_BAL"), ("bill_amount", f"BILL_AMT{i}"), ("payment_amount", f"PAY_AMT{i}"), ("raw_repayment_status", pay)]:
            mismatch = int(part[output_col].ne(original[source_col]).sum())
            check(f"{month} {source_col} → {output_col}", mismatch == 0, f"mismatched values={mismatch:,}")
    target_matches = outcome.set_index("customer_id").sort_index().default_next_month.equals(source_index.sort_index()[TARGET].rename("default_next_month"))
    check("Target kept once per customer, unchanged", target_matches and "default_next_month" not in monthly.columns, f"source positives={int(raw[TARGET].sum()):,}, outcome positives={int(outcome.default_next_month.sum()):,}; target absent from monthly fact")
    check("Source file unchanged during run", hashlib.sha256(args.input.read_bytes()).hexdigest() == source_hash, source_hash)
    args.report.parent.mkdir(parents=True, exist_ok=True)
    lines = ["# Transformation validation", "", f"- Input: `{args.input.name}`", f"- Input SHA-256: `{source_hash}`", f"- Source rows: {n:,}", "", "| Check | Result | Details |", "|---|---|---|"]
    lines += [f"| {name} | {'PASS' if ok else 'FAIL'} | {details} |" for name, ok, details in checks]
    lines += ["", "The target is stored only at customer grain. Do not sum it after joining to monthly rows. See `docs/data_model.md`.", ""]
    args.report.write_text("\n".join(lines), encoding="utf-8")
    if not all(ok for _, ok, _ in checks):
        raise ValueError(f"Validation failed; see {args.report}; output tables not written")
    args.output_dir.mkdir(parents=True, exist_ok=True)
    for name, table in [("dim_customer", customers), ("dim_month", months), ("fact_monthly_credit_card", monthly), ("fact_payment_outcome", outcome)]:
        table.to_csv(args.output_dir / f"{name}.csv", index=False, encoding="utf-8", lineterminator="\n")
        print(f"{name}: {len(table):,} rows")
    print(f"Validation: {args.report}")


if __name__ == "__main__":
    main()
