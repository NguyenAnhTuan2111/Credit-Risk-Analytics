param([string]$Server = 'localhost')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$connection = New-Object System.Data.SqlClient.SqlConnection "Server=$Server;Database=CreditRiskAnalytics;Integrated Security=True;TrustServerCertificate=True;Connection Timeout=10"
function Query([string]$sql) {
    $cmd = $connection.CreateCommand(); $cmd.CommandTimeout = 180; $cmd.CommandText = $sql
    $table = New-Object System.Data.DataTable
    try { $reader = $cmd.ExecuteReader(); try { $table.Load($reader) } finally { $reader.Close() } } finally { $cmd.Dispose() }
    return ,$table
}
function As-Markdown($table) {
    $names = @($table.Columns | ForEach-Object { $_.ColumnName })
    $lines = @(('| ' + ($names -join ' | ') + ' |'), ('| ' + (($names | ForEach-Object { '---' }) -join ' | ') + ' |'))
    foreach ($row in $table.Rows) {
        $cells = foreach ($name in $names) { if ($row[$name] -is [DBNull]) { 'NULL' } elseif ($row[$name] -is [DateTime]) { $row[$name].ToString('yyyy-MM-dd') } else { [string]$row[$name] } }
        $lines += '| ' + ($cells -join ' | ') + ' |'
    }
    return $lines
}
try {
    $connection.Open()
    $script = Get-Content (Join-Path $PSScriptRoot '01_views.sql') -Raw
    foreach ($batch in [regex]::Split($script, '(?im)^\s*GO\s*$')) {
        if ($batch.Trim()) { $cmd = $connection.CreateCommand(); $cmd.CommandTimeout=180; $cmd.CommandText=$batch; try { [void]$cmd.ExecuteNonQuery() } finally { $cmd.Dispose() } }
    }
    $validation = Query (Get-Content (Join-Path $PSScriptRoot '02_validation.sql') -Raw)
    if (@($validation.Rows | Where-Object { $_.result -ne 'PASS' }).Count -gt 0) { throw 'Validation failed' }
    $sections = [ordered]@{
        'Snapshot' = 'SELECT * FROM dbo.vw_portfolio_snapshot'
        'Monthly portfolio and payment' = 'SELECT * FROM dbo.vw_monthly_portfolio_repayment ORDER BY reporting_month'
        'Credit limit bands' = 'SELECT * FROM dbo.vw_credit_limit_distribution ORDER BY CASE credit_limit_band WHEN ''Negative'' THEN 0 WHEN ''Zero'' THEN 1 WHEN ''(0, 50000]'' THEN 2 WHEN ''(50000, 100000]'' THEN 3 WHEN ''(100000, 200000]'' THEN 4 WHEN ''(200000, 500000]'' THEN 5 WHEN ''>500000'' THEN 6 ELSE 7 END'
        'Bill-to-limit bands' = 'SELECT * FROM dbo.vw_monthly_bill_to_limit_distribution ORDER BY reporting_month,bill_to_limit_band'
        'Payment amount bands' = 'SELECT * FROM dbo.vw_monthly_payment_distribution ORDER BY reporting_month,payment_amount_band'
    }
    $lines = @('# Portfolio and repayment SQL validation', '', "- Server: $Server; SQL Server version: $($connection.ServerVersion); database: CreditRiskAnalytics.", '- Run: `powershell -NoProfile -ExecutionPolicy Bypass -File sql\analytics\run.ps1` (exit 0).', '- Ratios are decimal fractions; monetary totals are TWD. View definitions do not round before calculations.', '', '## Validation checks', '')
    $lines += As-Markdown $validation
    foreach ($title in $sections.Keys) { $lines += @('', "## $title", ''); $lines += As-Markdown (Query $sections[$title]) }
    $lines += @('', 'These are descriptive measures. Payment-to-bill is not a recovery rate; bill-to-limit is a proxy, not verified utilization. Credit limit is a repeated snapshot.', '')
    [System.IO.File]::WriteAllLines((Join-Path $root 'reports\portfolio_repayment_validation.md'), $lines, [System.Text.UTF8Encoding]::new($false))
    Write-Host 'Views created and validation passed.'
} finally { $connection.Close() }
