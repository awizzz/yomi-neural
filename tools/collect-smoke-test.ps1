$ErrorActionPreference = "Stop"

$source = Join-Path $env:APPDATA "YourOnlyMoveIsHUSTLE\yomi_neural"
if (-not (Test-Path $source)) {
    throw "YOMI Neural user data was not found at %APPDATA%\YourOnlyMoveIsHUSTLE\yomi_neural"
}

$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$desktop = [Environment]::GetFolderPath("Desktop")
$work = Join-Path $env:TEMP "yomi-neural-smoke-$stamp"
$zip = Join-Path $desktop "yomi-neural-smoke-$stamp.zip"

if (Test-Path $work) {
    Remove-Item $work -Recurse -Force
}
New-Item -ItemType Directory -Path $work | Out-Null

$config = Join-Path $source "config.json"
if (Test-Path $config) {
    Copy-Item $config (Join-Path $work "config.json")
}

$telemetry = Join-Path $source "telemetry\decisions.jsonl"
if (Test-Path $telemetry) {
    New-Item -ItemType Directory -Path (Join-Path $work "telemetry") | Out-Null
    Copy-Item $telemetry (Join-Path $work "telemetry\decisions.jsonl")
}

$manifest = [ordered]@{
    collected_at = (Get-Date).ToString("o")
    platform = "Windows"
    yomi_user_dir = "%APPDATA%\YourOnlyMoveIsHUSTLE"
    config_present = (Test-Path $config)
    telemetry_present = (Test-Path $telemetry)
}
$manifest | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $work "manifest.json") -Encoding UTF8

if (Test-Path $zip) {
    Remove-Item $zip -Force
}
Compress-Archive -Path (Join-Path $work "*") -DestinationPath $zip -CompressionLevel Optimal
Remove-Item $work -Recurse -Force

Write-Host "Smoke-test bundle created: $zip"
