param([string]$Server = 'localhost')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$connection = New-Object System.Data.SqlClient.SqlConnection "Server=$Server;Database=CreditRiskAnalytics;Integrated Security=True;TrustServerCertificate=True;Connection Timeout=10"
function Query([string]$sql) {
    $cmd=$connection.CreateCommand(); $cmd.CommandTimeout=180; $cmd.CommandText=$sql
    $table=New-Object System.Data.DataTable
    try { $reader=$cmd.ExecuteReader(); try { $table.Load($reader) } finally { $reader.Close() } } finally { $cmd.Dispose() }
    return ,$table
}
function As-Markdown($table) {
    $names=@($table.Columns | ForEach-Object { $_.ColumnName })
    $lines=@(('| '+($names -join ' | ')+' |'), ('| '+(($names | ForEach-Object {'---'}) -join ' | ')+' |'))
    foreach ($row in $table.Rows) {
        $cells=foreach ($name in $names) { if ($row[$name] -is [DBNull]) {'NULL'} elseif ($row[$name] -is [DateTime]) {$row[$name].ToString('yyyy-MM-dd')} else {[string]$row[$name]} }
        $lines+='| '+($cells -join ' | ')+' |'
    }
    return $lines
}
try {
    $connection.Open()
    $sql=Get-Content (Join-Path $PSScriptRoot '03_delinquency_views.sql') -Raw
    foreach ($batch in [regex]::Split($sql,'(?im)^\s*GO\s*$')) {
        if ($batch.Trim()) { $cmd=$connection.CreateCommand(); $cmd.CommandTimeout=180; $cmd.CommandText=$batch; try {[void]$cmd.ExecuteNonQuery()} finally {$cmd.Dispose()} }
    }
    $validation=Query (Get-Content (Join-Path $PSScriptRoot '04_delinquency_validation.sql') -Raw)
    if (@($validation.Rows | Where-Object {$_.result -ne 'PASS'}).Count -gt 0) {throw 'Validation failed'}
    $sections=[ordered]@{
        'Monthly positive PAY' = 'SELECT * FROM dbo.vw_pay_positive_monthly ORDER BY reporting_month'
        'Monthly raw PAY distribution' = 'SELECT * FROM dbo.vw_pay_status_monthly_distribution ORDER BY reporting_month,raw_repayment_status'
        'Positive PAY frequency per customer' = 'SELECT positive_pay_months,COUNT_BIG(*) customers FROM dbo.vw_customer_pay_summary GROUP BY positive_pay_months ORDER BY positive_pay_months'
        'Longest positive streak per customer' = 'SELECT longest_positive_streak,COUNT_BIG(*) customers FROM dbo.vw_customer_pay_summary GROUP BY longest_positive_streak ORDER BY longest_positive_streak'
        'Maximum raw PAY code per customer' = 'SELECT maximum_raw_pay_code,COUNT_BIG(*) customers FROM dbo.vw_customer_pay_summary GROUP BY maximum_raw_pay_code ORDER BY maximum_raw_pay_code'
        'Transitions by month pair' = 'SELECT * FROM dbo.vw_positive_pay_transition_summary ORDER BY current_month'
        'Sample transition matrix April to May' = 'SELECT * FROM dbo.vw_pay_transition_matrix WHERE previous_month=''20050401'' AND current_month=''20050501'' ORDER BY previous_pay_code,current_pay_code'
        'Independent source records for customers 1 to 3' = 'SELECT customer_id,reporting_month,raw_repayment_status FROM dbo.fact_monthly_credit_card WHERE customer_id IN (1,2,3) ORDER BY customer_id,reporting_month'
        'Transitions for customers 1 to 3' = 'SELECT customer_id,previous_month,current_month,previous_pay_code,current_pay_code,positive_code_change FROM dbo.vw_pay_transitions WHERE customer_id IN (1,2,3) ORDER BY customer_id,current_month'
    }
    $lines=@('# Delinquency and repayment status transition validation','',"- Server: $Server; SQL Server version: $($connection.ServerVersion); database: CreditRiskAnalytics.",'- Command: `powershell -NoProfile -ExecutionPolicy Bypass -File sql\analytics\run_delinquency.ps1` (exit 0).','- Rates are fractions; only observed transition cells are displayed.','', '## Validation checks','')
    $lines+=As-Markdown $validation
    foreach ($title in $sections.Keys) {$lines+=@('',"## $title",''); $lines+=As-Markdown (Query $sections[$title])}
    $lines+=@('','The sampled source records and independently derived transitions are shown side by side in separate sections; all 150,000 transitions are also checked with a direct previous-month self-join.','')
    [System.IO.File]::WriteAllLines((Join-Path $root 'reports\delinquency_roll_rate_validation.md'),$lines,[System.Text.UTF8Encoding]::new($false))
    Write-Host 'PAY views created and validation passed.'
} finally {$connection.Close()}
