"""Audit the original UCI XLS without altering its data."""
import argparse
import hashlib
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
PAY = ["PAY_0", "PAY_2", "PAY_3", "PAY_4", "PAY_5", "PAY_6"]
TARGET = "default payment next month"
EXPECTED = (["ID", "LIMIT_BAL", "SEX", "EDUCATION", "MARRIAGE", "AGE"] + PAY
            + [f"BILL_AMT{i}" for i in range(1, 7)]
            + [f"PAY_AMT{i}" for i in range(1, 7)] + [TARGET])


def counts(series):
    return ", ".join(f"{key}: {value}" for key, value in series.value_counts(dropna=False).sort_index().items())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, default=ROOT / "data/raw/default of credit card clients.xls")
    parser.add_argument("--output", type=Path, default=ROOT / "reports/data_audit.md")
    args = parser.parse_args()
    if not args.input.is_file():
        parser.error(f"Input file not found: {args.input}")
    # The first row of the original XLS is a title; the second contains column names.
    df = pd.read_excel(args.input, header=1, engine="xlrd")
    missing = [col for col in EXPECTED if col not in df.columns]
    extra = [col for col in df.columns if col not in EXPECTED]
    lines = ["# Data Audit — UCI Default of Credit Card Clients", "",
             f"- Input: `{args.input.name}`", f"- SHA-256: `{hashlib.sha256(args.input.read_bytes()).hexdigest()}`",
             f"- Rows: {len(df):,}", f"- Columns: {len(df.columns)}",
             f"- Missing expected columns: {missing or 'none'}", f"- Unexpected columns: {extra or 'none'}", "",
             "## Columns, types and missing values", "", "| Column | pandas dtype | Missing |", "|---|---|---:|"]
    for col in df.columns:
        lines.append(f"| {col} | {df[col].dtype} | {df[col].isna().sum():,} |")
    lines += ["", "## Duplicates", "", f"- Exact duplicate rows (after first): {df.duplicated().sum():,}"]
    if "ID" in df:
        lines.append(f"- Duplicate ID rows (after first, excluding missing): {df['ID'].dropna().duplicated().sum():,}")
        lines.append(f"- Rows with a repeated non-missing ID (all occurrences): {df['ID'].notna().mul(df['ID'].duplicated(keep=False)).sum():,}")
    if TARGET in df:
        lines += ["", "## Target distribution", "", "| Value | Count | % of all rows |", "|---|---:|---:|"]
        for value, count in df[TARGET].value_counts(dropna=False).sort_index().items():
            lines.append(f"| {value} | {count:,} | {count / len(df) * 100:.2f}% |")
    lines += ["", "## Payment status values", "", "Counts include every observed code. UCI documents -1 and 1–9; it does not define 0 or -2 on its dataset page. No interpretation is assumed.", ""]
    for col in PAY:
        if col in df:
            lines.append(f"- **{col}**: {counts(df[col])}")
    lines += ["", "## Basic validity checks", "", "Counts identify values for review, not records to remove.", ""]
    checks = {"ID missing or nonpositive": ("ID", lambda s: s.isna() | (s <= 0)),
              "LIMIT_BAL missing or nonpositive": ("LIMIT_BAL", lambda s: s.isna() | (s <= 0)),
              "AGE missing or nonpositive": ("AGE", lambda s: s.isna() | (s <= 0)),
              "SEX outside documented 1–2 (including missing)": ("SEX", lambda s: ~s.isin([1, 2])),
              "EDUCATION outside documented 1–4 (including missing)": ("EDUCATION", lambda s: ~s.isin([1, 2, 3, 4])),
              "MARRIAGE outside documented 1–3 (including missing)": ("MARRIAGE", lambda s: ~s.isin([1, 2, 3])),
              "Target outside 0–1 (including missing)": (TARGET, lambda s: ~s.isin([0, 1]))}
    for label, (col, check) in checks.items():
        if col in df:
            lines.append(f"- {label}: {check(df[col]).sum():,}")
    for col in [f"BILL_AMT{i}" for i in range(1, 7)] + [f"PAY_AMT{i}" for i in range(1, 7)]:
        if col in df:
            lines.append(f"- {col}: negative={(df[col] < 0).sum():,}; zero={(df[col] == 0).sum():,}; min={df[col].min()}; max={df[col].max()}")
    lines += ["", "Documented categories are from the [UCI dataset page](https://archive.ics.uci.edu/dataset/350/defaultofcreditcardclients). Negative bill amounts are flagged for review, not asserted to be invalid. See `docs/cleaning_decisions.md`.", ""]
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text("\n".join(lines), encoding="utf-8")
    print(f"Audit written to {args.output}")


if __name__ == "__main__":
    main()
