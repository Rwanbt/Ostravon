<#
.SYNOPSIS
  Uninstall the durable OST-TECH-04 Blender MCP environment.
.DESCRIPTION
  Stops the isolated Blender session, then removes ONLY the dedicated install
  directory (venv + isolated Blender profile). It refuses system/temp roots.
  The OpenCode entry must be removed separately (see README).
#>
param(
    [string]$InstallDir = "C:\Users\scott\Documents\Projet par défaut\Ost-Tech-04\blender-mcp",
    [switch]$Force
)
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
& (Join-Path $here "stop.ps1") -InstallDir $InstallDir

if (-not (Test-Path $InstallDir)) { Write-Host "Nothing to remove: $InstallDir"; exit 0 }
$resolved = (Resolve-Path $InstallDir).Path
$blocked = @($env:TEMP, $env:USERPROFILE, "C:\", "C:\Users", "C:\Windows", "C:\Program Files")
if ($blocked -contains $resolved.TrimEnd('\')) { throw "Refusing to remove protected path: $resolved" }
if (-not (Test-Path (Join-Path $resolved "venv\Scripts\python.exe"))) {
    throw "Refusing to remove $resolved : it does not look like the OST-TECH-04 Blender MCP install"
}
if (-not $Force) {
    Write-Host "Dry run: would remove $resolved (re-run with -Force to delete)."
    exit 0
}
Remove-Item -LiteralPath $resolved -Recurse -Force
Write-Host "Removed $resolved. Global Blender profile and OpenCode config were not touched."
