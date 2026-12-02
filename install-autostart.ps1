# Register / Unregister AI_TokenWatch auto-start on Windows logon
param(
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'
$startupDir = [Environment]::GetFolderPath('Startup')
$lnkPath    = Join-Path $startupDir 'AI_TokenWatch.lnk'
$baseDir    = $PSScriptRoot
$exePath    = Join-Path $baseDir 'TokenDashboard.exe'
$launchPs1  = Join-Path $baseDir 'launch.ps1'

if ($Uninstall) {
    if (Test-Path -LiteralPath $lnkPath) {
        Remove-Item -LiteralPath $lnkPath -Force
        Write-Host "Removed startup shortcut: $lnkPath" -ForegroundColor Yellow
    } else {
        Write-Host "Startup shortcut not found: $lnkPath" -ForegroundColor DarkGray
    }
    exit 0
}

$wsh = New-Object -ComObject WScript.Shell
$sc = $wsh.CreateShortcut($lnkPath)
if (Test-Path -LiteralPath $exePath) {
    $sc.TargetPath       = $exePath
    $sc.Arguments        = '-NoBrowser'
} else {
    $sc.TargetPath       = 'powershell.exe'
    $sc.Arguments        = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$launchPs1`" -NoBrowser"
}
$sc.WorkingDirectory = $baseDir
$sc.WindowStyle      = 7
$sc.Description      = 'AI TokenWatch background collector & local dashboard server'
$iconPath = Join-Path $baseDir 'icon.ico'
if (Test-Path -LiteralPath $iconPath) { $sc.IconLocation = $iconPath }
$sc.Save()

Write-Host "Registered Windows logon auto-start: $lnkPath" -ForegroundColor Green
Write-Host "Target: $($sc.TargetPath) $($sc.Arguments)" -ForegroundColor Cyan
