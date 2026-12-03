param([string]$Container = 'garage-sqlserver')

$ErrorActionPreference = 'Stop'
$migration = Join-Path $PSScriptRoot 'migrations\20261118__branch_coordinates.sql'
& docker cp $migration "${Container}:/tmp/branch_coordinates.sql"
if ($LASTEXITCODE -ne 0) { throw 'Khong chep duoc migration vao container SQL Server.' }
$command = 'export SQLCMDPASSWORD="${SA_PASSWORD:-$MSSQL_SA_PASSWORD}"; if [ -x /opt/mssql-tools18/bin/sqlcmd ]; then tool=/opt/mssql-tools18/bin/sqlcmd; else tool=/opt/mssql-tools/bin/sqlcmd; fi; exec "$tool" -S localhost -U sa -C -b -i /tmp/branch_coordinates.sql'
& docker exec $Container bash -lc $command
if ($LASTEXITCODE -ne 0) { throw 'Migration toa do that bai.' }
Write-Host 'Da kiem tra cot ViDo, KinhDo va rang buoc toa do chi nhanh.'
