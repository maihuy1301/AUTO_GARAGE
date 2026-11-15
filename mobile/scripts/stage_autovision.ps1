# Kept under the legacy filename so existing setup commands continue to work.
$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
$assetRoot = Join-Path $repoRoot 'mobile\asset\autovision'
$weightsPath = Join-Path $assetRoot 'car_classifier.tflite'
$manifestPath = Join-Path $assetRoot 'model_manifest.json'
$mappingPath = Join-Path $assetRoot 'class_mapping.json'
foreach ($path in @($weightsPath, $manifestPath, $mappingPath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Thieu asset nhan dien xe: $path. Can lay day du bo model, mapping va manifest V8."
    }
}
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$classes = Get-Content -LiteralPath $mappingPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($manifest.version -ne 'efficientnet_b3_basic_v8' -or
    $manifest.architecture -ne 'efficientnet_b3' -or
    $manifest.num_classes -ne 920 -or $classes.Count -ne 920 -or
    $manifest.input_size -ne 300 -or $manifest.input_channels -ne 3 -or
    $manifest.output_type -ne 'logits' -or
    $manifest.preprocessing.crop_policy -ne 'resize_short_edge_then_center_crop' -or
    $manifest.preprocessing.eval_resize -ne 320 -or
    $manifest.preprocessing.crop_size -ne 300) {
    throw 'Asset khong dung bo EfficientNet-B3 V8/920 voi tien xu ly 320 -> crop 300.'
}
for ($index = 0; $index -lt $classes.Count; $index++) {
    $item = $classes[$index]
    if ($item.index -ne $index -or
        [string]::IsNullOrWhiteSpace($item.class_id) -or
        [string]::IsNullOrWhiteSpace($item.make) -or
        [string]::IsNullOrWhiteSpace($item.model)) {
        throw "Nhan o vi tri $index khong hop le hoac sai thu tu. Khong duoc dung mapping V5 voi model V8."
    }
}
if (@($classes | ForEach-Object { $_.class_id } | Sort-Object -Unique).Count -ne 920) {
    throw 'Class ID bi trung trong mapping V8.'
}
$modelHash = (Get-FileHash -LiteralPath $weightsPath -Algorithm SHA256).Hash.ToLowerInvariant()
if ([string]::IsNullOrWhiteSpace($manifest.model_sha256) -or $modelHash -ne $manifest.model_sha256) {
    throw 'Hash file TFLite khong khop manifest. Can copy lai dung model V8, khong chi sua ten phien ban.'
}
$sizeMB = [math]::Round((Get-Item -LiteralPath $weightsPath).Length / 1MB, 2)
Write-Output "EfficientNet-B3 V8: 920 lop; checkpoint epoch $($manifest.selected_epoch)/$($manifest.training_epochs); $sizeMB MiB."
Write-Output "Model SHA256: $modelHash"
Write-Output 'Model, mapping, manifest va tien xu ly da khop. Script chi kiem tra, khong tai model hoac ghi du lieu.'
