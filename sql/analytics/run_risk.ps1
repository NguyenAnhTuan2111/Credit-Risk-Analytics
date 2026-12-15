param([string]$Server='localhost')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$connection=New-Object System.Data.SqlClient.SqlConnection "Server=$Server;Database=CreditRiskAnalytics;Integrated Security=True;TrustServerCertificate=True;Connection Timeout=10"
function Query([string]$sql) {
 $cmd=$connection.CreateCommand();$cmd.CommandTimeout=180;$cmd.CommandText=$sql
 $table=New-Object System.Data.DataTable
 try {$reader=$cmd.ExecuteReader();try {$table.Load($reader)} finally {$reader.Close()}} finally {$cmd.Dispose()}
 return ,$table
}
try {
 $connection.Open()
 $script=Get-Content (Join-Path $PSScriptRoot '05_risk_views.sql') -Raw
 foreach($batch in [regex]::Split($script,'(?im)^\s*GO\s*$')) {if($batch.Trim()) {$cmd=$connection.CreateCommand();$cmd.CommandTimeout=180;$cmd.CommandText=$batch;try {[void]$cmd.ExecuteNonQuery()} finally {$cmd.Dispose()}}}
 $validation=Query (Get-Content (Join-Path $PSScriptRoot '06_risk_validation.sql') -Raw)
 if(@($validation.Rows | Where-Object {$_.result -ne 'PASS'}).Count -gt 0){throw 'SQL validation failed'}
 $data=Join-Path $root 'data\processed'
 $exports=[ordered]@{
  'risk_sql_features.csv'='SELECT * FROM dbo.vw_customer_risk_features ORDER BY customer_id';
  'risk_sql_flags.csv'='SELECT * FROM dbo.vw_customer_warning_flags ORDER BY customer_id';
  'risk_sql_segments.csv'='SELECT * FROM dbo.vw_customer_risk_segments ORDER BY customer_id';
  'risk_sql_segment_outcomes.csv'='SELECT * FROM dbo.vw_risk_segment_outcomes ORDER BY monitoring_segment';
  'risk_sql_warning_outcomes.csv'='SELECT * FROM dbo.vw_warning_indicator_outcomes ORDER BY indicator';
  'risk_sql_outcomes.csv'='SELECT customer_id,default_next_month FROM dbo.fact_payment_outcome ORDER BY customer_id'
 }
 foreach($name in $exports.Keys) {$table=Query $exports[$name];$table | Export-Csv -LiteralPath (Join-Path $data $name) -NoTypeInformation -Encoding UTF8}
 $validation | Export-Csv -LiteralPath (Join-Path $data 'risk_sql_checks.csv') -NoTypeInformation -Encoding UTF8
 Write-Host 'Risk views, SQL checks and CSV exports completed.'
} finally {$connection.Close()}
