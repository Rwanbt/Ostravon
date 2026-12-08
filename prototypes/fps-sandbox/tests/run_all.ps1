# Windows counterpart of run_all.sh: runner self-test, every headless suite and
# the network probes listed in tests/scenarios.txt (the single shared list).
# Usage: tests/run_all.ps1 -Godot C:\path\godot.exe [-SkipNetwork]
param(
    [Parameter(Mandatory = $true)]
    [string]$Godot,
    [switch]$SkipNetwork
)

$ErrorActionPreference = 'Stop'
$project = Split-Path -Parent $PSScriptRoot
$commit = (& git -C $project rev-parse --short HEAD 2>$null)
if (-not $commit) { $commit = 'unknown' }
$repository = (& git -C $project rev-parse --show-toplevel 2>$null)
if (-not $repository) { $repository = $project }
$logDir = $env:OSTRAVON_TEST_LOG_DIR
if (-not $logDir) {
    $logDir = Join-Path $repository ("build/test-logs/$commit-" + [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ'))
}
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$SuiteTimeout = 300
$NegativeTimeout = 10
$ErrorPattern = 'SCRIPT ERROR|^ERROR:'
$SummaryPattern = '(\d+) passed, (\d+) failed'
$script:failed = @()
$script:total = 0

# Each run gets its own user:// (APPDATA on Windows) so preferences never leak.
function New-IsolatedDataHome {
    $path = Join-Path $logDir ('user-data-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $path | Out-Null
    return $path
}

function Invoke-Isolated([string]$log, [int]$limit, [string[]]$arguments) {
    $previous = $env:APPDATA
    $env:APPDATA = New-IsolatedDataHome
    try {
        $process = Start-Process -FilePath $Godot -ArgumentList $arguments -WorkingDirectory $project `
            -RedirectStandardOutput $log -RedirectStandardError "$log.err" -WindowStyle Hidden -PassThru
        if (-not $process.WaitForExit($limit * 1000)) {
            Stop-Process -InputObject $process -Force
            return 'timeout'
        }
        return $process.ExitCode
    } finally {
        $env:APPDATA = $previous
        if (Test-Path "$log.err") { Get-Content -LiteralPath "$log.err" | Add-Content -LiteralPath $log }
    }
}

# Returns "ok <passed>" or "FAIL <reason>".
function Test-Suite([string]$log, [int]$limit, [string[]]$arguments) {
    $status = Invoke-Isolated $log $limit (@('--headless', '--path', '.') + $arguments)
    $lines = @(Get-Content -LiteralPath $log -ErrorAction SilentlyContinue)
    $summary = $lines | Select-String -Pattern $SummaryPattern | Select-Object -Last 1
    if ($status -eq 'timeout') { return "FAIL timeout after ${limit}s" }
    if ($status -ne 0) { return "FAIL exit $status" }
    if ($lines -match $ErrorPattern) { return 'FAIL error in log' }
    if (-not $summary) { return 'FAIL no summary' }
    if ($summary.Matches[0].Groups[2].Value -ne '0') { return "FAIL $($summary.Matches[0].Value)" }
    return "ok $($summary.Matches[0].Groups[1].Value)"
}

function Convert-ProbeArguments([string]$flags, [int]$port) {
    $switches = @{ '--host-mode' = 'HostMode'; '--duel' = 'Duel'; '--arsenal' = 'Arsenal';
        '--aim-hotfix' = 'AimHotfix'; '--feel' = 'Feel'; '--parity' = 'Parity'; '--projectiles' = 'Projectiles'; '--pvp-sprint' = 'PvpSprint' }
    $values = @{ '--rtt' = 'LabRtt'; '--jitter' = 'Jitter'; '--loss' = 'Loss' }
    $result = @{ Godot = $Godot; Port = $port }
    $tokens = @($flags -split '\s+' | Where-Object { $_ })
    for ($index = 0; $index -lt $tokens.Count; $index++) {
        $token = $tokens[$index]
        if ($switches.ContainsKey($token)) { $result[$switches[$token]] = $true }
        elseif ($values.ContainsKey($token)) { $index++; $result[$values[$token]] = $tokens[$index] }
        else { throw "Unknown probe flag in scenarios.txt: $token" }
    }
    return $result
}

Write-Output "Logs: $logDir"
foreach ($check in 'deliberate_failure_check', 'missing_summary_check', 'hang_check') {
    $verdict = Test-Suite (Join-Path $logDir "negative-$check.log") $NegativeTimeout @('--script', "res://tests/negative/$check.gd")
    if ($verdict -like 'ok*') { Write-Output "FAIL  negative $check accepted by the runner"; exit 1 }
    Write-Output ("ok    {0,-34} rejected ({1})" -f "negative $check", $verdict.Substring(5))
}

$scenarios = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'scenarios.txt') | Where-Object { $_ -and -not $_.StartsWith('#') }
foreach ($suite in Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*_test.gd') {
    if (-not ($scenarios -like "suite|$($suite.BaseName)|*")) { Write-Output "Unlisted suite: $($suite.BaseName)"; exit 1 }
}

$importLog = Join-Path $logDir 'import.log'
$importStatus = Invoke-Isolated $importLog $SuiteTimeout @('--headless', '--path', '.', '--editor', '--import')
if ($importStatus -ne 0 -or (Get-Content -LiteralPath $importLog) -match $ErrorPattern) {
    Write-Output "FAIL  import (exit $importStatus), see $importLog"
    exit 1
}

$port = 17700
foreach ($line in $scenarios) {
    $kind, $name, $arguments = $line -split '\|', 3
    if ($kind -eq 'suite') {
        $log = Join-Path $logDir "$name.log"
        $verdict = Test-Suite $log $SuiteTimeout @('--fixed-fps', $arguments, '--script', "res://tests/$name.gd")
        if ($verdict -like 'ok*') {
            $script:total += [int]$verdict.Substring(3)
            Write-Output ("ok    {0,-34} {1} passed" -f $name, $verdict.Substring(3))
        } else {
            $script:failed += $name
            Write-Output ("FAIL  {0,-34} {1}, see {2}" -f $name, $verdict.Substring(5), $log)
        }
    } elseif ($kind -eq 'network') {
        $port++
        if ($SkipNetwork) { continue }
        $log = Join-Path $logDir "network-$name.log"
        $probeArguments = Convert-ProbeArguments $arguments $port
        $previous = $env:APPDATA
        $env:APPDATA = New-IsolatedDataHome
        $probeOk = $false
        $global:LASTEXITCODE = 0
        try {
            & (Join-Path $PSScriptRoot 'run_arena_network_probe.ps1') @probeArguments *> $log
            $probeOk = ($LASTEXITCODE -eq 0)
        } catch {
            "Probe aborted: $_" | Add-Content -LiteralPath $log
        } finally {
            $env:APPDATA = $previous
        }
        if ($probeOk) {
            $passes = @(Select-String -LiteralPath $log -Pattern '^PASS').Count
            $script:total += $passes
            Write-Output ("ok    {0,-34} {1} passed" -f "network $name", $passes)
        } else {
            $script:failed += "network $name"
            Write-Output ("FAIL  {0,-34} see {1}" -f "network $name", $log)
        }
    }
}

Write-Output "Total: $($script:total) checks · logs in $logDir"
if ($script:failed.Count -gt 0) {
    Write-Output "Failed: $($script:failed -join ', ')"
    exit 1
}
