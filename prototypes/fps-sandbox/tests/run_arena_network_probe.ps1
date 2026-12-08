param(
    [Parameter(Mandatory = $true)]
    [string]$Godot,
    [ValidateRange(1, 65535)]
    [int]$Port = 17061,
    [switch]$HostMode,
    [switch]$Duel,
    [switch]$Arsenal,
    [switch]$AimHotfix,
    [switch]$Feel,
    [switch]$Parity,
    [switch]$Projectiles,
    [switch]$PvpSprint,
    [int]$LabRtt = 0,
    [int]$Jitter = 0,
    [double]$Loss = 0
)

$ErrorActionPreference = 'Stop'
if (($Duel -or $Feel -or $Arsenal -or $AimHotfix -or $Parity -or $Projectiles -or $PvpSprint) -and $HostMode) { throw 'The duel probe uses a dedicated server and two clients.' }
$project = Split-Path -Parent $PSScriptRoot
$logDir = Join-Path ([IO.Path]::GetTempPath()) ('ostravon-arena-probe-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $logDir | Out-Null
$processes = [ordered]@{}

function Get-ProbeScript {
    if ($PvpSprint) { return 'res://tests/arena_pvp_sprint_probe.gd' }
    if ($Projectiles) { return 'res://tests/arena_projectile_probe.gd' }
    if ($Duel) { return 'res://tests/arena_duel_probe.gd' }
    if ($Arsenal) { return 'res://tests/arena_arsenal_probe.gd' }
    if ($AimHotfix) { return 'res://tests/arena_aim_hotfix_probe.gd' }
    if ($Feel) { return 'res://tests/arena_network_feel_probe.gd' }
    if ($Parity) { return 'res://tests/arena_parity_probe.gd' }
    return 'res://tests/arena_network_probe.gd'
}

function Start-Probe([string]$role) {
    $arguments = @('--headless', '--max-fps', '120', '--path', '.', '--script',
        (Get-ProbeScript), '--', "--probe=$role", "--test-port=$Port")
    $arguments += ('"--probe-sync=' + (Join-Path $logDir 'bravo-checked') + '"')
    $arguments += @("--probe-rtt=$LabRtt", "--probe-jitter=$Jitter", "--probe-loss=$Loss")
    if ($HostMode) { $arguments += '--host-mode' }
    $processes[$role] = Start-Process -FilePath $Godot -ArgumentList $arguments -WorkingDirectory $project `
        -RedirectStandardOutput (Join-Path $logDir "$role.out") `
        -RedirectStandardError (Join-Path $logDir "$role.err") -WindowStyle Hidden -PassThru
}

function Wait-ForServer([string]$marker) {
    $deadline = [DateTime]::UtcNow.AddSeconds(6)
    $log = Join-Path $logDir 'server.out'
    while ([DateTime]::UtcNow -lt $deadline) {
        if (Select-String -Quiet -SimpleMatch -Pattern $marker -LiteralPath $log -ErrorAction SilentlyContinue) { return }
        if ($processes['server'].HasExited) { break }
        Start-Sleep -Milliseconds 50
    }
    throw "Server did not report '$marker'. Logs: $logDir"
}

try {
    Start-Probe 'server'
    Wait-ForServer 'ENet server listens'
    Start-Probe 'alpha'
    if (!$HostMode) {
        Wait-ForServer '1 joueur(s)'
        Start-Probe 'bravo'
    }
    $ok = $true
    foreach ($role in $processes.Keys) {
        $process = $processes[$role]
        if (!$process.WaitForExit(28000)) {
            throw "$role timed out. Logs: $logDir"
        }
        Write-Output "=== $role (exit $($process.ExitCode)) ==="
        Get-Content -LiteralPath (Join-Path $logDir "$role.out")
        $errors = @(Get-Content -LiteralPath (Join-Path $logDir "$role.err"))
        if ($errors.Count -gt 0) { $errors | Write-Output }
        if ($process.ExitCode -ne 0 -or ($errors -match 'SCRIPT ERROR|^ERROR:')) { $ok = $false }
    }
    Write-Output "Logs: $logDir"
    if (!$ok) { exit 1 }
} finally {
    foreach ($process in $processes.Values) {
        if (!$process.HasExited) { Stop-Process -InputObject $process }
    }
}
