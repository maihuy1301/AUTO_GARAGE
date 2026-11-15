param([string]$Container = 'garage-sqlserver')

$ErrorActionPreference = 'Stop'
$migration = Join-Path $PSScriptRoot 'migrations\20261113__vehicle_manual_description.sql'
if (-not (Test-Path -LiteralPath $migration)) {
    throw "Khong tim thay migration: $migration"
}
& docker cp $migration "${Container}:/tmp/vehicle_manual_description.sql"
if ($LASTEXITCODE -ne 0) { throw 'Khong the chep migration vao SQL Server. Kiem tra Docker/container.' }

# Use the password already configured inside the container. Never echo it.
$command = 'export SQLCMDPASSWORD="${SA_PASSWORD:-$MSSQL_SA_PASSWORD}"; if [ -x /opt/mssql-tools18/bin/sqlcmd ]; then tool=/opt/mssql-tools18/bin/sqlcmd; else tool=/opt/mssql-tools/bin/sqlcmd; fi; exec "$tool" -S localhost -U sa -C -b -i /tmp/vehicle_manual_description.sql'
& docker exec $Container bash -lc $command
if ($LASTEXITCODE -ne 0) { throw 'Migration that bai. Khong khoi dong backend truoc khi sua loi nay.' }
Write-Host 'Da them/kiem tra HangXeNhapTay va DongXeNhapTay. Du lieu xe cu duoc giu nguyen.'
