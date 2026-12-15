param([Parameter(Mandatory=$true)][int]$Port, [string]$AdomdPath = (Join-Path ${env:ProgramFiles} 'Microsoft Power BI Desktop\bin\Microsoft.PowerBI.AdomdClient.dll'))
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root 'reports/powerbi_07_6_live_results.json'
if (-not (Test-Path -LiteralPath $AdomdPath)) { throw 'ADOMD client not found. Supply -AdomdPath for your Power BI Desktop installation.' }
try { Add-Type -Path $AdomdPath -ErrorAction Stop } catch [System.Reflection.ReflectionTypeLoadException] { }
$dax = New-Object Microsoft.AnalysisServices.AdomdClient.AdomdConnection "Data Source=localhost:$Port"
$sql = New-Object System.Data.SqlClient.SqlConnection 'Server=localhost;Database=CreditRiskAnalytics;Integrated Security=True;TrustServerCertificate=True'
function Read-Rows($connection, [string]$query) {
    $command = $connection.CreateCommand(); $command.CommandText = $query; $command.CommandTimeout = 180
    $reader = $command.ExecuteReader(); $rows = @()
    try { while ($reader.Read()) { $row = [ordered]@{}; for ($i=0; $i -lt $reader.FieldCount; $i++) { $key=$reader.GetName($i); if ($key -match '\[([^\]]+)\]$') {$key=$Matches[1]}; $v=$reader.GetValue($i); if ($v -is [DBNull]) {$v=$null}; $row[$key]=$v }; $rows += [pscustomobject]$row } } finally { $reader.Close() }
    return ,$rows
}
try {
    $dax.Open(); $sql.Open()
    $result = [ordered]@{}
    $result.dax_core = Read-Rows $dax @'
EVALUATE ROW("customers",[Total Customers],"monthly",[Monthly Records],"limit",[Total Credit Limit],"defaults",[Observed Defaults],"default_rate",[Observed Default Rate],"transitions",[Transition Count])
'@
    $result.dax_segment = Read-Rows $dax @'
EVALUATE SUMMARIZECOLUMNS('Customer'[monitoring_segment], "customers",[Total Customers],"defaults",[Observed Defaults],"rate",[Observed Default Rate],"lift",[Default Rate Lift],"capture",[Default Capture Rate])
'@
    $result.dax_warnings = Read-Rows $dax @'
EVALUATE SELECTCOLUMNS(ADDCOLUMNS(CROSSJOIN(VALUES('Customer'[monitoring_segment]), VALUES('Indicator'[indicator])), "coverage", CALCULATE([Warning Flag Coverage]), "flagged_rate", CALCULATE([Flagged Default Rate])), "monitoring_segment", 'Customer'[monitoring_segment], "indicator", 'Indicator'[indicator], "coverage", [coverage], "flagged_rate", [flagged_rate])
'@
    $result.dax_matrix = Read-Rows $dax @'
EVALUATE SELECTCOLUMNS(ADDCOLUMNS(CROSSJOIN(VALUES('Month Pair'[month_pair]), VALUES('PAY From'[pay_code]), VALUES('PAY To'[pay_code])), "cell_count", CALCULATE([Transition Count]), "denominator", CALCULATE([Transition Count], REMOVEFILTERS('PAY To')), "rate", CALCULATE([Transition Rate])), "month_pair", 'Month Pair'[month_pair], "source_code", 'PAY From'[pay_code], "destination_code", 'PAY To'[pay_code], "cell_count", [cell_count], "denominator", [denominator], "rate", [rate])
'@
    $result.sql_core = Read-Rows $sql @'
SELECT (SELECT COUNT_BIG(*) FROM dbo.vw_pbi_customer) customers, (SELECT COUNT_BIG(*) FROM dbo.vw_pbi_monthly) monthly, (SELECT SUM(credit_limit) FROM dbo.vw_pbi_customer) [limit], (SELECT COUNT_BIG(*) FROM dbo.fact_payment_outcome WHERE default_next_month=1) defaults, (SELECT COUNT_BIG(*) FROM dbo.vw_pbi_transitions) transitions
'@
    $result.sql_segment = Read-Rows $sql @'
SELECT c.monitoring_segment,COUNT_BIG(*) customers,SUM(CONVERT(bigint,o.default_next_month)) defaults FROM dbo.vw_pbi_customer c JOIN dbo.fact_payment_outcome o ON c.customer_id=o.customer_id GROUP BY c.monitoring_segment
'@
    $result.sql_warnings = Read-Rows $sql @'
SELECT c.monitoring_segment,w.indicator, SUM(CASE WHEN w.flag_value=1 THEN 1 ELSE 0 END) flagged, SUM(CASE WHEN w.flag_value IN (0,1) THEN 1 ELSE 0 END) known, SUM(CASE WHEN w.flag_value=1 THEN CONVERT(bigint,o.default_next_month) ELSE 0 END) flagged_defaults FROM dbo.vw_pbi_warning_detail w JOIN dbo.vw_pbi_customer c ON c.customer_id=w.customer_id JOIN dbo.fact_payment_outcome o ON o.customer_id=w.customer_id GROUP BY c.monitoring_segment,w.indicator
'@
    $result.sql_matrix = Read-Rows $sql @'
WITH cells AS (SELECT month_pair,previous_pay_code,current_pay_code,COUNT_BIG(*) n FROM dbo.vw_pbi_transitions GROUP BY month_pair,previous_pay_code,current_pay_code), den AS (SELECT month_pair,previous_pay_code,SUM(n) n FROM cells GROUP BY month_pair,previous_pay_code) SELECT p.month_pair, f.pay_code source_code,t.pay_code destination_code,COALESCE(c.n,0) cell_count,COALESCE(d.n,0) denominator FROM dbo.vw_pbi_month_pair p CROSS JOIN dbo.vw_pbi_pay_code f CROSS JOIN dbo.vw_pbi_pay_code t LEFT JOIN cells c ON c.month_pair=p.month_pair AND c.previous_pay_code=f.pay_code AND c.current_pay_code=t.pay_code LEFT JOIN den d ON d.month_pair=p.month_pair AND d.previous_pay_code=f.pay_code
'@
    $result | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $out -Encoding UTF8
    Write-Output "Saved $out"
} finally { if ($dax.State -eq 'Open') {$dax.Close()}; if ($sql.State -eq 'Open') {$sql.Close()} }
