<#
.SYNOPSIS
  Stop only the Blender process started by start.ps1 (PID read from blender.pid).
#>
param(
    [string]$InstallDir = "C:\Users\scott\Documents\Projet par défaut\Ost-Tech-04\blender-mcp"
)
$ErrorActionPreference = "Stop"
$pidFile = Join-Path $InstallDir "blender.pid"
if (-not (Test-Path $pidFile)) { Write-Host "No blender.pid in $InstallDir; nothing to stop."; exit 0 }
$processId = [int](Get-Content $pidFile -Raw).Trim()
$process = Get-Process -Id $processId -ErrorAction SilentlyContinue
if ($null -eq $process) {
    Remove-Item $pidFile -Force
    Write-Host "PID $processId is not running; stale pid file removed."
    exit 0
}
if ($process.ProcessName -notmatch '^blender') { throw "PID $processId is $($process.ProcessName), not Blender; refusing to stop it." }
Stop-Process -Id $processId
Start-Sleep -Seconds 2
if (Get-NetTCPConnection -State Listen -LocalPort 9876 -ErrorAction SilentlyContinue) {
    throw "Port 9876 still listening after stopping PID $processId"
}
Remove-Item $pidFile -Force
Write-Host "Stopped isolated Blender PID $processId; port 9876 closed."
