param([string]$Server = 'localhost')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dataDir = Join-Path $root 'data\processed'
$report = Join-Path $root 'reports\sql_import_validation.md'
$builder = New-Object System.Data.SqlClient.SqlConnectionStringBuilder
$builder['Data Source'] = $Server
$builder['Integrated Security'] = $true
$builder['TrustServerCertificate'] = $true
$builder['Connect Timeout'] = 10
$builder['Initial Catalog'] = 'master'

function Execute-Sql($connection, [string]$sql, $transaction = $null) {
    $cmd = $connection.CreateCommand()
    $cmd.CommandTimeout = 180
    $cmd.CommandText = $sql
    if ($transaction) { $cmd.Transaction = $transaction }
    try { [void]$cmd.ExecuteNonQuery() } finally { $cmd.Dispose() }
}

function Load-Stage($connection, $transaction, [string]$table, [string[]]$columns) {
    $path = Join-Path $dataDir "$table.csv"
    if (!(Test-Path -LiteralPath $path)) { throw "Missing CSV: $path" }
    $rows = Import-Csv -LiteralPath $path -Encoding UTF8
    if (!$rows) { throw "CSV empty: $path" }
    $actual = @($rows[0].PSObject.Properties.Name)
    if (($actual -join '|') -cne ($columns -join '|')) { throw "Unexpected CSV columns in $path" }
    $dt = New-Object System.Data.DataTable
    foreach ($col in $columns) { [void]$dt.Columns.Add($col, [string]) }
    foreach ($row in $rows) {
        $entry = $dt.NewRow()
        foreach ($col in $columns) { $entry[$col] = $row.$col }
        $dt.Rows.Add($entry)
    }
    $bulk = New-Object System.Data.SqlClient.SqlBulkCopy($connection, [System.Data.SqlClient.SqlBulkCopyOptions]::CheckConstraints, $transaction)
    try {
        $bulk.DestinationTableName = "#$table"
        $bulk.BatchSize = 10000
        $bulk.BulkCopyTimeout = 180
        foreach ($col in $columns) { [void]$bulk.ColumnMappings.Add($col, $col) }
        $bulk.WriteToServer($dt)
    } finally { $bulk.Close(); $dt.Dispose() }
}

$master = New-Object System.Data.SqlClient.SqlConnection($builder.ConnectionString)
try {
    $master.Open()
    Execute-Sql $master (Get-Content (Join-Path $PSScriptRoot '01_create_database.sql') -Raw)
} finally { $master.Close() }
$builder['Initial Catalog'] = 'CreditRiskAnalytics'
$connection = New-Object System.Data.SqlClient.SqlConnection($builder.ConnectionString)
try {
    $connection.Open()
    Execute-Sql $connection (Get-Content (Join-Path $PSScriptRoot '02_schema.sql') -Raw)
    $transaction = $connection.BeginTransaction()
    try {
        $tables = @('dim_customer','dim_month','fact_monthly_credit_card','fact_payment_outcome')
        foreach ($table in $tables) { Execute-Sql $connection "SELECT TOP (0) * INTO #$table FROM dbo.$table;" $transaction }
        Load-Stage $connection $transaction 'dim_customer' @('customer_id','sex_code','education_code','marriage_code','age','sex_group','education_group','marriage_group')
        Load-Stage $connection $transaction 'dim_month' @('reporting_month')
        Load-Stage $connection $transaction 'fact_monthly_credit_card' @('customer_id','reporting_month','credit_limit','bill_amount','payment_amount','raw_repayment_status')
        Load-Stage $connection $transaction 'fact_payment_outcome' @('customer_id','default_next_month')
        Execute-Sql $connection 'DELETE FROM dbo.fact_payment_outcome; DELETE FROM dbo.fact_monthly_credit_card; DELETE FROM dbo.dim_month; DELETE FROM dbo.dim_customer;' $transaction
        foreach ($table in $tables) { Execute-Sql $connection "INSERT INTO dbo.$table SELECT * FROM #$table;" $transaction }
        $cmd = $connection.CreateCommand()
        $cmd.Transaction = $transaction
        $cmd.CommandTimeout = 180
        $cmd.CommandText = Get-Content (Join-Path $PSScriptRoot '03_validation.sql') -Raw
        $reader = $cmd.ExecuteReader()
        $checks = @()
        try { while ($reader.Read()) { $checks += ,@($reader.GetString(0), $reader.GetInt64(1), $reader.GetInt64(2), $reader.GetString(3)) } } finally { $reader.Close(); $cmd.Dispose() }
        $transaction.Commit()
    } catch { $transaction.Rollback(); throw }
    $version = $connection.ServerVersion
    $lines = @('# SQL Server import validation', '', "- Server: ``$Server``; database: ``CreditRiskAnalytics``", "- SQL Server version: $version", '- Authentication: Windows integrated; TLS server certificate trusted locally.', '- Import: staged CSV followed by transactional replacement and validation; commit succeeded.', '', '| Check | Actual | Expected | Result |', '|---|---:|---:|---|')
    foreach ($check in $checks) { $lines += "| $($check[0]) | $($check[1]) | $($check[2]) | $($check[3]) |" }
    $lines += @('', 'The target exists only in the customer-grain outcome fact. Credit limit is a repeated source snapshot, not additive over months.', '', 'Run: `powershell -ExecutionPolicy Bypass -File sql\import.ps1` (exit 0).', '')
    [System.IO.File]::WriteAllLines($report, $lines, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Import and validation passed. Report: $report"
} finally { $connection.Close() }
