# Register / Unregister AI_TokenWatch auto-start on Windows logon
#  - Startup shortcut: starts the server once at logon
#  - Scheduled task "AI_TokenWatch Watchdog": at logon + every 10 minutes it runs
#    launch.ps1 -EnsureRunning, which restarts the server only if it stopped responding.
#    (Per-user task, no admin rights needed.)
# ASCII-only on purpose (PowerShell 5.1 reads a no-BOM script as ANSI).
param(
    [switch]$Uninstall,
    [int]$IntervalMinutes = 10
)

$ErrorActionPreference = 'Stop'
$startupDir = [Environment]::GetFolderPath('Startup')
$lnkPath    = Join-Path $startupDir 'AI_TokenWatch.lnk'
$baseDir    = $PSScriptRoot
$exePath    = Join-Path $baseDir 'TokenDashboard.exe'
$launchPs1  = Join-Path $baseDir 'launch.ps1'
$taskName   = 'AI_TokenWatch Watchdog'

if ($Uninstall) {
    if (Test-Path -LiteralPath $lnkPath) {
        Remove-Item -LiteralPath $lnkPath -Force
        Write-Host "Removed startup shortcut: $lnkPath" -ForegroundColor Yellow
    } else {
        Write-Host "Startup shortcut not found: $lnkPath" -ForegroundColor DarkGray
    }
    if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
        Write-Host "Removed scheduled task: $taskName" -ForegroundColor Yellow
    }
    exit 0
}

# Command used by both the shortcut and the watchdog task.
# TokenDashboard.exe is unsigned, so Windows Smart App Control / App Control blocks it
# (CodeIntegrity event 3077) and the server never starts at logon. Use the signed
# Windows binaries instead: conhost --headless runs PowerShell without any window flash.
$psExe      = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$conhostExe = Join-Path $env:WINDIR 'System32\conhost.exe'
$psArgs     = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$launchPs1`" -NoBrowser -EnsureRunning"
if (Test-Path -LiteralPath $conhostExe) {
    $target  = $conhostExe
    $cmdArgs = "--headless `"$psExe`" $psArgs"
} else {
    $target  = $psExe
    $cmdArgs = $psArgs
}

# 1) Startup shortcut
$wsh = New-Object -ComObject WScript.Shell
$sc = $wsh.CreateShortcut($lnkPath)
$sc.TargetPath       = $target
$sc.Arguments        = $cmdArgs
$sc.WorkingDirectory = $baseDir
$sc.WindowStyle      = 7
$sc.Description      = 'AI TokenWatch background collector & local dashboard server'
$iconPath = Join-Path $baseDir 'icon.ico'
if (Test-Path -LiteralPath $iconPath) { $sc.IconLocation = $iconPath }
$sc.Save()
Write-Host "Registered Windows logon auto-start: $lnkPath" -ForegroundColor Green

# 2) Watchdog scheduled task (logon + repeat every N minutes, forever)
try {
    $user    = "$env:USERDOMAIN\$env:USERNAME"
    $action  = New-ScheduledTaskAction -Execute $target -Argument $cmdArgs -WorkingDirectory $baseDir
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User $user
    $repeat  = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes $IntervalMinutes)
    $trigger.Repetition = $repeat.Repetition
    $trigger.Delay = 'PT1M'
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
    $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger @($trigger, $repeat) -Settings $settings `
        -Principal $principal -Description 'Keeps the AI TokenWatch local collector server alive' -Force | Out-Null
    Write-Host "Registered watchdog task: $taskName (every $IntervalMinutes min)" -ForegroundColor Green
} catch {
    Write-Host "Watchdog task registration failed: $($_.Exception.Message)" -ForegroundColor Red
}
Write-Host "Target: $target $cmdArgs" -ForegroundColor Cyan
