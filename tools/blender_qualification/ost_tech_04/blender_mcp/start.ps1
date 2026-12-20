<#
.SYNOPSIS
  Start the isolated Blender 5.3.0 session with MCP addon on 127.0.0.1:9876.
.PARAMETER Scene
  Optional .blend file to open in the isolated session.
#>
param(
    [string]$InstallDir = "C:\Users\scott\Documents\Projet par défaut\Ost-Tech-04\blender-mcp",
    [string]$Scene = "",
    [int]$TimeoutSeconds = 30
)
$ErrorActionPreference = "Stop"
$blender = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
$pidFile = Join-Path $InstallDir "blender.pid"
if (-not (Test-Path (Join-Path $InstallDir "blender\scripts\addons\addon.py"))) {
    throw "Blender MCP is not installed in $InstallDir (run install.ps1 first)"
}

$existing = Get-NetTCPConnection -State Listen -LocalPort 9876 -ErrorAction SilentlyContinue
if ($existing) {
    Write-Host "Port 9876 is already served by PID $($existing[0].OwningProcess); nothing started."
    exit 0
}

$env:BLENDER_USER_CONFIG = Join-Path $InstallDir "blender\config"
$env:BLENDER_USER_SCRIPTS = Join-Path $InstallDir "blender\scripts"
$env:DISABLE_TELEMETRY = "true"
$env:BLENDER_MCP_DISABLE_TELEMETRY = "true"
$env:MCP_DISABLE_TELEMETRY = "true"
$env:BLENDERMCP_NO_UPDATE_CHECK = "1"
$env:BLENDER_MCP_SAFE_MODE = "1"

if ($Scene -ne "") {
    $process = Start-Process -FilePath $blender -ArgumentList $Scene -PassThru
} else {
    $process = Start-Process -FilePath $blender -PassThru
}
$process.Id | Set-Content $pidFile

$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
do {
    Start-Sleep -Milliseconds 500
    $listener = Get-NetTCPConnection -State Listen -LocalPort 9876 -ErrorAction SilentlyContinue
} while (-not $listener -and (Get-Date) -lt $deadline -and -not $process.HasExited)

if (-not $listener) { throw "Blender MCP did not open 127.0.0.1:9876 within $TimeoutSeconds s" }
Write-Host "Blender MCP listening on 127.0.0.1:9876 (Blender PID $($process.Id), safe mode, telemetry off)"
