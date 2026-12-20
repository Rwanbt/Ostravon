<#
.SYNOPSIS
  Durable, local-only install of MCP for Blender 2.6.7 for OSTRAVON.

.DESCRIPTION
  Creates (or repairs) a dedicated environment OUTSIDE %TEMP%:
    <InstallDir>\venv                       pinned Python 3.12 environment
    <InstallDir>\blender\scripts\addons     bundled addon.py (from the PyPI wheel)
    <InstallDir>\blender\config             isolated userpref.blend (addon enabled)
  It never touches the global Blender profile (%APPDATA%\Blender Foundation) nor
  the global OpenCode configuration. Telemetry is disabled by environment
  variables at launch time; the local socket stays on 127.0.0.1:9876.
#>
param(
    [string]$InstallDir = "C:\Users\scott\Documents\Projet par défaut\Ost-Tech-04\blender-mcp",
    [string]$PythonExe = "C:\Users\scott\AppData\Local\Programs\Python\Python312\python.exe",
    [string]$UvExe = "C:\Users\scott\.local\bin\uv.exe",
    [string]$BlenderExe = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
)
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$lock = Join-Path $here "requirements.lock"
$venv = Join-Path $InstallDir "venv"
$addonDir = Join-Path $InstallDir "blender\scripts\addons"
$configDir = Join-Path $InstallDir "blender\config"

if (-not (Test-Path $lock)) { throw "Missing $lock" }
if (-not (Test-Path $PythonExe)) { throw "Python 3.12 not found: $PythonExe" }
if (-not (Test-Path $UvExe)) { throw "uv not found: $UvExe" }
if (-not (Test-Path $BlenderExe)) { throw "Blender 5.3.0 not found: $BlenderExe" }

New-Item -ItemType Directory -Force -Path $addonDir, $configDir | Out-Null
if (-not (Test-Path (Join-Path $venv "Scripts\python.exe"))) {
    & $UvExe venv --python $PythonExe $venv
    if ($LASTEXITCODE -ne 0) { throw "uv venv failed ($LASTEXITCODE)" }
}
& $UvExe pip install --python (Join-Path $venv "Scripts\python.exe") --requirement $lock
if ($LASTEXITCODE -ne 0) { throw "uv pip install failed ($LASTEXITCODE)" }

$bundledAddon = Join-Path $venv "Lib\site-packages\blender_mcp\bundled\addon.py"
if (-not (Test-Path $bundledAddon)) { throw "Bundled addon.py missing from the wheel" }
Copy-Item $bundledAddon (Join-Path $addonDir "addon.py") -Force

$env:BLENDER_USER_CONFIG = $configDir
$env:BLENDER_USER_SCRIPTS = (Join-Path $InstallDir "blender\scripts")
& $BlenderExe --background --python-exit-code 1 --python (Join-Path $here "enable_addon.py") | Out-Host
if ($LASTEXITCODE -ne 0) { throw "Addon enable failed ($LASTEXITCODE)" }

Write-Host "OST-TECH-04 Blender MCP installed in $InstallDir"
Write-Host "OpenCode project config expects: $venv\Scripts\python.exe -m blender_mcp"
