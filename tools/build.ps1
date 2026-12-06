# Builds the Windows game into build\windows (DockFlow3D.exe and DockFlow3D.pck) with the
# "Windows Desktop" preset in export_presets.cfg. Needs Godot 4.7.2 and its export templates
# (Godot editor: Editor > Manage Export Templates; they go to %APPDATA%\Godot\export_templates).
#   powershell -ExecutionPolicy Bypass -File tools\build.ps1 [-Godot <path to Godot console exe>] [-Debug]
param([string]$Godot = "", [switch]$Debug)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not $Godot) {
    $found = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter "Godot_v4.7.2-stable_win64_console.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { $Godot = $found.FullName }
    elseif (Get-Command godot -ErrorAction SilentlyContinue) { $Godot = (Get-Command godot).Source }
    else { throw "Godot 4.7.2 not found: pass -Godot <path to the console exe>" }
}
$templates = Join-Path $env:APPDATA "Godot\export_templates\4.7.2.stable"
if (-not (Test-Path (Join-Path $templates "windows_release_x86_64.exe"))) {
    throw "Export templates for 4.7.2 are missing in $templates (Godot editor: Editor > Manage Export Templates)"
}
$out = Join-Path $root "build\windows"
New-Item -ItemType Directory -Force $out | Out-Null
$mode = if ($Debug) { "--export-debug" } else { "--export-release" }
& $Godot --headless --path $root --import | Out-Null
& $Godot --headless --path $root $mode "Windows Desktop" (Join-Path $out "DockFlow3D.exe")
if (-not (Test-Path (Join-Path $out "DockFlow3D.pck"))) { throw "export failed: see the output above" }
Get-ChildItem $out | Format-Table Name, @{n="MB"; e={[math]::Round($_.Length / 1MB, 1)}}
Write-Host "Built $out\DockFlow3D.exe"
