[CmdletBinding()]
param(
    [ValidateSet('WithConfirmedManualEntry', 'ModelOnly')]
    [string]$Scope = 'WithConfirmedManualEntry',
    [switch]$Stage
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
& git -C $repoRoot rev-parse --show-toplevel | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Khong o trong repository AUTO_GARAGE.' }

# Whole feature dependency set: model + confirm/manual form + API + migration.
# Other working-tree changes are left outside the index.
$files = @(
    'mobile/asset/autovision/car_classifier.tflite'
    'mobile/asset/autovision/class_mapping.json'
    'mobile/asset/autovision/model_manifest.json'
    'mobile/asset/autovision/README.md'
    'mobile/scripts/stage_autovision.ps1'
    'mobile/lib/features/vehicles/data/efficientnet_b3_recognizer.dart'
    'mobile/lib/features/vehicles/domain/vehicle_models.dart'
    'mobile/lib/features/vehicles/presentation/vehicle_form_sheet.dart'
    'mobile/test/features/vehicles/autovision_recognizer_test.dart'
    'mobile/test/features/vehicles/efficientnet_b3_recognizer_test.dart'
    'mobile/test/features/vehicles/efficientnet_b3_preprocessing_test.dart'
    'mobile/test/features/vehicles/image_source_flow_test.dart'
    'mobile/test/features/vehicles/manual_vehicle_form_test.dart'
    'mobile/test/features/vehicles/v8_model_assets_test.dart'
    'backend/src/main/java/com/garage/dto/CreateVehicleRequest.java'
    'backend/src/main/java/com/garage/dto/UpdateVehicleRequest.java'
    'backend/src/main/java/com/garage/dto/VehicleIdentityValidation.java'
    'backend/src/main/java/com/garage/entity/Xe.java'
    'backend/src/main/java/com/garage/service/VehicleService.java'
    'backend/src/main/java/com/garage/service/InvoiceService.java'
    'backend/src/main/java/com/garage/service/RepairOrderService.java'
    'backend/src/main/java/com/garage/service/TechnicianExecutionService.java'
    'backend/src/test/java/com/garage/service/VehicleServiceTest.java'
    'backend/src/test/java/com/garage/dto/VehicleIdentityValidationTest.java'
    'database/GarageManagementSystem.sql'
    'database/migrations/20261113__vehicle_manual_description.sql'
    'database/apply-vehicle-manual-migration.ps1'
    'frontend/src/features/vehicles/components/VehicleFormModal.tsx'
    'frontend/src/types/vehicle.types.ts'
    'docs/efficientnet_b3/UPGRADE_V5_TO_V8.md'
    'docs/efficientnet_b3/v8_release_summary.json'
    'scripts/prepare-v8-commit.ps1'
)
if ($Scope -eq 'ModelOnly') {
    $files = @(
        'mobile/asset/autovision/car_classifier.tflite'
        'mobile/asset/autovision/class_mapping.json'
        'mobile/asset/autovision/model_manifest.json'
        'mobile/asset/autovision/README.md'
        'mobile/scripts/stage_autovision.ps1'
        'mobile/lib/features/vehicles/data/efficientnet_b3_recognizer.dart'
        'mobile/test/features/vehicles/efficientnet_b3_preprocessing_test.dart'
        'mobile/test/features/vehicles/v8_model_assets_test.dart'
        'docs/efficientnet_b3/UPGRADE_V5_TO_V8.md'
        'docs/efficientnet_b3/v8_release_summary.json'
        'scripts/prepare-v8-commit.ps1'
    )
}
if (@($files | Where-Object { $_ -match '(?i)\.docx$' }).Count -gt 0) {
    throw 'File Word .docx khong duoc nam trong bo commit nay.'
}
foreach ($relative in $files) {
    if (-not (Test-Path -LiteralPath (Join-Path $repoRoot $relative) -PathType Leaf)) {
        throw "Thieu file phu thuoc can commit: $relative"
    }
}
& (Join-Path $repoRoot 'mobile/scripts/stage_autovision.ps1')
if ($LASTEXITCODE -ne 0) { throw 'Kiem tra model V8 that bai.' }
$alreadyStaged = @(& git -C $repoRoot diff --cached --name-only)
if ($LASTEXITCODE -ne 0) { throw 'Khong doc duoc Git index.' }
$wordFiles = @($alreadyStaged | Where-Object { $_ -match '(?i)\.docx$' })
if ($wordFiles.Count -gt 0) {
    throw ('Dang co file Word trong index. Bo stage cac file nay truoc; script khong xoa file local: ' + ($wordFiles -join ', '))
}
$unrelated = @($alreadyStaged | Where-Object { $_ -notin $files })
if ($unrelated.Count -gt 0) {
    throw ("Index da co file ngoai bo V8. Hay xem va xu ly rieng truoc khi dung script; script khong tu unstage: " + ($unrelated -join ', '))
}
& git -C $repoRoot diff --check -- @files
if ($LASTEXITCODE -ne 0) { throw 'Git diff check that bai.' }
Write-Host "Pham vi ${Scope}: $($files.Count) file; khong bao gom .docx:"
$files | ForEach-Object { Write-Host "  $_" }
if (-not $Stage) {
    Write-Host 'Chi kiem tra: chua stage, commit, push hay chuyen nhanh.'
    Write-Host "De stage dung danh sach nay: .\scripts\prepare-v8-commit.ps1 -Scope $Scope -Stage"
    return
}
& git -C $repoRoot add -- @files
if ($LASTEXITCODE -ne 0) { throw 'Git add that bai.' }
& git -C $repoRoot diff --cached --check
if ($LASTEXITCODE -ne 0) { throw 'Staged diff check that bai.' }
& git -C $repoRoot diff --cached --stat
if ($LASTEXITCODE -ne 0) { throw 'Khong doc duoc staged diff.' }
Write-Host 'Da stage bo V8. Chua commit/push. Hay xem git diff --cached truoc khi commit.'
