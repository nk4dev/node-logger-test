param(
    [ValidateSet("run", "clean")]
    [string]$Action = "run",
    [string]$Version = "v28.0.0-nightly202612154ad989044d",
    [string]$Entry = ".\index.mjs"
)

$ErrorActionPreference = "Stop"
$root = Join-Path $env:TEMP "node28-box"

if ($Action -eq "clean") {
    if (Test-Path -LiteralPath $root) {
        Remove-Item -LiteralPath $root -Recurse -Force
        Write-Host "Deleted: $root"
    }
    exit 0
}

$zipName = "node-$Version-win-x64.zip"
$url = "https://nodejs.org/download/nightly/$Version/$zipName"
$zipPath = Join-Path $root $zipName
$extractDir = Join-Path $root "runtime"

New-Item -ItemType Directory -Path $extractDir -Force | Out-Null

# ダウンロード＆展開
if (-not (Test-Path -LiteralPath $zipPath)) {
    Invoke-WebRequest -Uri $url -OutFile $zipPath
}
Expand-Archive -Path $zipPath -DestinationPath $extractDir -Force

# node.exe を探して実行（このプロセス内だけ PATH を差し替え）
$nodeExe = (Get-ChildItem -LiteralPath $extractDir -Filter "node.exe" -Recurse | Select-Object -First 1).FullName
$prevPath = $env:PATH
$env:PATH = "$(Split-Path $nodeExe);$prevPath"

try {
    & $nodeExe --experimental-logger $Entry
} finally {
    $env:PATH = $prevPath
}
