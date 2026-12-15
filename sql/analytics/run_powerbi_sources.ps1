param([string]$Server='localhost')
$ErrorActionPreference='Stop'
$c=New-Object System.Data.SqlClient.SqlConnection "Server=$Server;Database=CreditRiskAnalytics;Integrated Security=True;TrustServerCertificate=True;Connection Timeout=10"
try {
 $c.Open()
 $sql=Get-Content (Join-Path $PSScriptRoot '07_powerbi_sources.sql') -Raw
 foreach($batch in [regex]::Split($sql,'(?im)^\s*GO\s*$')) {if($batch.Trim()) {$cmd=$c.CreateCommand();$cmd.CommandTimeout=180;$cmd.CommandText=$batch;try {[void]$cmd.ExecuteNonQuery()} finally {$cmd.Dispose()}}}
 $cmd=$c.CreateCommand(); $cmd.CommandTimeout=180
 $cmd.CommandText="SELECT (SELECT COUNT_BIG(*) FROM dbo.vw_pbi_customer) customers,(SELECT COUNT_BIG(*) FROM dbo.vw_pbi_warning_detail) warnings,(SELECT COUNT_BIG(*) FROM dbo.vw_pbi_transitions) transitions,(SELECT COUNT_BIG(*) FROM dbo.vw_pbi_month_pair) pairs,(SELECT COUNT_BIG(*) FROM dbo.vw_pbi_pay_code) codes,(SELECT COUNT_BIG(*) FROM (SELECT customer_id,indicator FROM dbo.vw_pbi_warning_detail GROUP BY customer_id,indicator HAVING COUNT_BIG(*)>1) d) warning_duplicates"
 $r=$cmd.ExecuteReader();try {if($r.Read()){ $counts=@();for($i=0;$i -lt $r.FieldCount;$i++){ $counts+=$r.GetInt64($i) };Write-Host "customers=$($counts[0]); warnings=$($counts[1]); transitions=$($counts[2]); pairs=$($counts[3]); codes=$($counts[4]); warning_duplicates=$($counts[5])";if(($counts -join ',') -ne '30000,240000,150000,5,12,0'){throw 'Unexpected source counts'} }} finally {$r.Close();$cmd.Dispose()}
 $cmd=$c.CreateCommand();$cmd.CommandTimeout=180;$cmd.CommandText=Get-Content (Join-Path $PSScriptRoot '08_powerbi_validation.sql') -Raw
 $r=$cmd.ExecuteReader();try {while($r.Read()) { $name=$r.GetString(0);$actual=[decimal]$r.GetValue(1);$expected=[decimal]$r.GetValue(2);if($actual -ne $expected){throw "Source validation failed: $name ($actual vs $expected)"};Write-Host "$name : $actual PASS" }} finally {$r.Close();$cmd.Dispose()}
} finally {$c.Close()}
