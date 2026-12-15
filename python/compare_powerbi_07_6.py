"""Compare read-only Desktop DAX results with independent SQL aggregates."""
import json
from collections import defaultdict
from pathlib import Path

root = Path(__file__).resolve().parents[1]
data = json.loads((root / 'reports/powerbi_07_6_live_results.json').read_text(encoding='utf-8-sig'))
issues = []
checks = 0

def check(label, actual, expected, tolerance=1e-10):
    global checks
    checks += 1
    if actual is None or expected is None:
        ok = actual is None and expected is None
    else:
        ok = abs(actual - expected) <= tolerance
    if not ok:
        issues.append(f'{label}: DAX={actual}, SQL/expected={expected}')

core = data['dax_core'][0]
sql_core = data['sql_core'][0]
for name in ('customers', 'monthly', 'limit', 'defaults', 'transitions'):
    check('core ' + name, core[name], sql_core[name])
check('default rate', core['default_rate'], sql_core['defaults'] / sql_core['customers'])
for name, expected in {'customers':30000, 'monthly':180000, 'limit':5024529680, 'defaults':6636, 'transitions':150000}.items():
    check('baseline ' + name, core[name], expected)

segments = {row['monitoring_segment']: row for row in data['sql_segment']}
expected_counts = {'Low Monitoring Priority':16453, 'Medium Monitoring Priority':8625, 'High Monitoring Priority':4922}
for row in data['dax_segment']:
    name = row['monitoring_segment']; source = segments[name]
    rate = source['defaults'] / source['customers']
    for field in ('customers', 'defaults'):
        check(f'{name} {field}', row[field], source[field])
    check(f'{name} baseline customers', row['customers'], expected_counts[name])
    check(f'{name} rate', row['rate'], rate)
    check(f'{name} lift', row['lift'], rate / (sql_core['defaults'] / sql_core['customers']))
    check(f'{name} capture', row['capture'], source['defaults'] / sql_core['defaults'])

warnings = {(r['monitoring_segment'], r['indicator']):r for r in data['sql_warnings']}
for row in data['dax_warnings']:
    key = row['monitoring_segment'], row['indicator']; source = warnings[key]
    coverage = source['flagged'] / source['known'] if source['known'] else None
    flag_rate = source['flagged_defaults'] / source['flagged'] if source['flagged'] else None
    check(f'{key} warning coverage', row['coverage'], coverage)
    check(f'{key} flagged default rate', row['flagged_rate'], flag_rate)

key = lambda r: (r['month_pair'], r['source_code'], r['destination_code'])
sql_matrix = {key(r):r for r in data['sql_matrix']}
row_rates = defaultdict(float); pairs = defaultdict(int); blanks = 0; zeros = 0
for row in data['dax_matrix']:
    k = key(row); source = sql_matrix[k]; den = source['denominator']; count = source['cell_count']
    # COUNTROWS returns BLANK for empty sets; matrix measure must instead produce zero for a valid denominator.
    check(f'{k} count', row['cell_count'] or 0, count)
    check(f'{k} denominator', row['denominator'] or 0, den)
    check(f'{k} rate', row['rate'], count / den if den else None)
    if den:
        row_rates[k[:2]] += row['rate'] or 0
        if count == 0 and row['rate'] == 0: zeros += 1
    elif row['rate'] is None: blanks += 1
    pairs[k[0]] += count
for k, value in row_rates.items(): check(f'{k} row sum', value, 1)
for pair, total in pairs.items(): check(f'{pair} total', total, 30000)

lines = ['# Task 07.6 — Live SQL/DAX comparison', '',
         'Read-only queries against the open Power BI Desktop semantic model and localhost SQL Server. This is not GUI interaction testing.', '',
         f'- Comparisons: {checks}; mismatches: {len(issues)}.',
         f'- Matrix: {len(data["dax_matrix"])} cells; {len(pairs)} month pairs; {zeros} verified zero rates with valid denominator; {blanks} verified BLANK cells with undefined denominator.',
         f'- SQL totals by pair: {dict(sorted(pairs.items()))}.',
         f'- Core DAX: {core}.', '', '## Differences', '']
lines += ['- ' + s for s in issues] if issues else ['- None.']
lines += ['', 'Raw results: `reports/powerbi_07_6_live_results.json`. Re-run `powerbi/validate_live_07_6.ps1` with the current Desktop Analysis Services port, then run this script.']
(root / 'reports/powerbi_07_6_automated_validation.md').write_text('\n'.join(lines)+'\n', encoding='utf-8')
print('\n'.join(lines))
raise SystemExit(1 if issues else 0)
