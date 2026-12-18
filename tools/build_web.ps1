$ErrorActionPreference = "Stop"
$projectDir = Split-Path -Parent $PSScriptRoot
$outDir = Join-Path $projectDir "builds\web"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64_console.exe"
if (-not (Test-Path $godot)) {
    throw "Godot 4.8 console binary not found at $godot"
}

& $godot --headless --path $projectDir --export-release "Web" (Join-Path $outDir "index.html")
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
Write-Output "Web export complete: $outDir\index.html"
