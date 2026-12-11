<#
.SYNOPSIS
  Opt-in reproducible runner for the Animation Lab check suite.

.DESCRIPTION
  Executes the existing check_*.gd tools under tools/human/animation with an
  explicitly supplied Godot executable and an external evidence directory.
  This script is opt-in: it is not wired into CI, the project, or the shared
  test registry, and it never edits project files.

  Every check is bounded by a per-check timeout. A check that exits nonzero or
  exceeds its timeout is recorded as a failure; a timed-out process tree is
  terminated and any surviving descendant is reported. Stdout/stderr and a
  qualification.json summary are preserved in the external evidence directory.

.PARAMETER GodotPath
  Path to the Godot 4.x executable to use.

.PARAMETER EvidenceDir
  Absolute external directory for logs and qualification evidence. It must be
  outside the repository.

.PARAMETER TimeoutSeconds
  Per-check timeout. Default 300; must be between 1 and 7200.

.PARAMETER Checks
  Optional subset of check names (with or without .gd). Default: every
  check_*.gd in this directory, sorted by name.

.PARAMETER ListChecks
  Print the available checks and exit without running them.

.EXAMPLE
  pwsh -File run_animation_qualification.ps1 `
    -GodotPath "C:\Users\me\Godot\Godot_v4.7.2-stable_win64_console.exe" `
    -EvidenceDir "$env:TEMP\ostravon-animation-qualification"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$GodotPath,

    [Parameter(Mandatory = $true)]
    [string]$EvidenceDir,

    [int]$TimeoutSeconds = 300,

    [string[]]$Checks,

    [switch]$ListChecks
)

$ErrorActionPreference = 'Stop'

function Get-ProjectRoot {
    return (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..')).Path
}

function Test-PathUnder {
    param(
        [string]$Path,
        [string]$Root
    )
    $separator = [IO.Path]::DirectorySeparatorChar
    $fullPath = [IO.Path]::GetFullPath($Path).TrimEnd('\', '/') + $separator
    $fullRoot = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/') + $separator
    return $fullPath.StartsWith($fullRoot, [StringComparison]::OrdinalIgnoreCase)
}

function Get-DescendantPids {
    param([int]$RootPid)

    $descendants = New-Object System.Collections.Generic.List[int]
    $queue = New-Object System.Collections.Queue
    $queue.Enqueue($RootPid)
    while ($queue.Count -gt 0) {
        $parentId = [int]$queue.Dequeue()
        $children = @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$parentId" -ErrorAction SilentlyContinue)
        foreach ($child in $children) {
            $childId = [int]$child.ProcessId
            if (-not $descendants.Contains($childId)) {
                $descendants.Add($childId)
                $queue.Enqueue($childId)
            }
        }
    }
    return $descendants
}

function Stop-ProcessTree {
    param([int]$RootPid)

    $children = @(Get-DescendantPids -RootPid $RootPid)
    $ordered = @($children)
    [array]::Reverse($ordered)
    foreach ($childId in $ordered) {
        Stop-Process -Id $childId -Force -ErrorAction SilentlyContinue
    }
    Stop-Process -Id $RootPid -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 300
    $remaining = @()
    foreach ($candidate in (@($RootPid) + $children)) {
        if (Get-Process -Id $candidate -ErrorAction SilentlyContinue) {
            $remaining += [int]$candidate
        }
    }
    return $remaining
}

function Resolve-CheckSelection {
    param(
        [string]$Root,
        [string[]]$Wanted
    )

    $available = @(Get-ChildItem -LiteralPath $Root -Filter 'check_*.gd' -File | Sort-Object Name)
    if ($available.Count -eq 0) {
        throw "No check_*.gd tools found in $Root"
    }
    if (-not $Wanted -or $Wanted.Count -eq 0) {
        return $available
    }
    $selected = New-Object System.Collections.Generic.List[object]
    foreach ($rawName in $Wanted) {
        $name = [IO.Path]::GetFileNameWithoutExtension($rawName)
        $match = @($available | Where-Object { $_.BaseName -ieq $name })
        if ($match.Count -ne 1) {
            throw "Unknown or ambiguous check: $rawName"
        }
        if (-not $selected.Contains($match[0])) {
            $selected.Add($match[0])
        }
    }
    return $selected
}

if ($TimeoutSeconds -lt 1 -or $TimeoutSeconds -gt 7200) {
    [Console]::Error.WriteLine("TimeoutSeconds must be between 1 and 7200.")
    exit 2
}

try {
    $projectRoot = Get-ProjectRoot
    $godot = (Resolve-Path -LiteralPath $GodotPath).Path
    if (-not (Test-Path -LiteralPath $godot -PathType Leaf)) {
        throw "GodotPath is not a file: $GodotPath"
    }
    $evidenceFull = [IO.Path]::GetFullPath($EvidenceDir)
    $repoRoot = $null
    try {
        $repoRoot = (& git -C $projectRoot rev-parse --show-toplevel 2>$null | Select-Object -First 1)
        if ($repoRoot) { $repoRoot = $repoRoot.Trim() }
    } catch {
        $repoRoot = $null
    }
    if (-not $repoRoot) {
        $repoRoot = $projectRoot
    }
    if ((Test-PathUnder -Path $evidenceFull -Root $repoRoot) -or
        (Test-PathUnder -Path $evidenceFull -Root $projectRoot)) {
        throw "EvidenceDir must be outside the repository: $evidenceFull"
    }
    $checkFiles = @(Resolve-CheckSelection -Root $PSScriptRoot -Wanted $Checks)
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 2
}

if ($ListChecks) {
    $checkFiles | ForEach-Object { $_.BaseName }
    exit 0
}

try {
    New-Item -ItemType Directory -Path $evidenceFull -Force | Out-Null
    $runId = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssfffZ') + "-$PID"
    $runDir = Join-Path $evidenceFull "animation-qualification-$runId"
    New-Item -ItemType Directory -Path $runDir -Force | Out-Null
} catch {
    [Console]::Error.WriteLine("Cannot create evidence directory: $($_.Exception.Message)")
    exit 2
}

$startedUtc = (Get-Date).ToUniversalTime()
$results = New-Object System.Collections.Generic.List[object]

foreach ($check in $checkFiles) {
    $name = $check.BaseName
    $stdoutPath = Join-Path $runDir "$name.stdout.log"
    $stderrPath = Join-Path $runDir "$name.stderr.log"
    $scriptPath = "res://tools/human/animation/$($check.Name)"
    $argumentLine = "--headless --path `"$projectRoot`" --script `"$scriptPath`""
    $checkStarted = (Get-Date).ToUniversalTime()
    $exitCode = $null
    $timedOut = $false
    $errorMessage = ""
    $leftover = @()
    $process = $null

    Write-Host ("RUN  {0}" -f $name)
    try {
        $process = Start-Process -FilePath $godot -ArgumentList $argumentLine `
            -WorkingDirectory $projectRoot `
            -RedirectStandardOutput $stdoutPath `
            -RedirectStandardError $stderrPath `
            -PassThru -NoNewWindow
        $finished = $process.WaitForExit($TimeoutSeconds * 1000)
        if (-not $finished) {
            $timedOut = $true
            Add-Content -LiteralPath $stderrPath -Value "`nRUNNER: timed out after $TimeoutSeconds s; terminating process tree." -Encoding utf8
            $leftover = @(Stop-ProcessTree -RootPid $process.Id)
            try {
                $process.WaitForExit(5000) | Out-Null
            } catch {
            }
        } else {
            $exitCode = $process.ExitCode
        }
    } catch {
        $errorMessage = $_.Exception.Message
        Add-Content -LiteralPath $stderrPath -Value "`nRUNNER: failed to start or wait: $errorMessage" -Encoding utf8
        if ($null -ne $process) {
            $leftover = @(Stop-ProcessTree -RootPid $process.Id)
        }
    }

    $checkEnded = (Get-Date).ToUniversalTime()
    $duration = [Math]::Round(($checkEnded - $checkStarted).TotalSeconds, 3)
    if ($timedOut) {
        $exitCode = -1
    }
    $passed = (-not $timedOut) -and ($errorMessage -eq "") -and ($null -ne $exitCode) -and
        ($exitCode -eq 0) -and ($leftover.Count -eq 0)
    $result = [pscustomobject]@{
        name         = $name
        script      = $scriptPath
        command     = "$godot $argumentLine"
        started_utc = $checkStarted.ToString('o')
        ended_utc   = $checkEnded.ToString('o')
        duration_s  = $duration
        exit_code   = $exitCode
        timed_out   = $timedOut
        passed      = $passed
        leftover_pids = @($leftover)
        stdout      = $stdoutPath
        stderr      = $stderrPath
        error       = $errorMessage
    }
    $results.Add($result)
    if ($passed) {
        Write-Host ("PASS {0} ({1:n1}s)" -f $name, $duration)
    } elseif ($timedOut) {
        Write-Host ("FAIL {0}: timed out after {1}s; leftover={2}" -f $name, $TimeoutSeconds, ($leftover -join ','))
    } else {
        Write-Host ("FAIL {0}: exit={1}{2}" -f $name, $exitCode,
            ($(if ($errorMessage) { "; $errorMessage" } else { "" })))
    }
}

$endedUtc = (Get-Date).ToUniversalTime()
$failed = @($results | Where-Object { -not $_.passed })
$timedOutCount = @($results | Where-Object { $_.timed_out }).Count
$summary = [pscustomobject]@{
    check_count      = $results.Count
    passed_count     = $results.Count - $failed.Count
    failed_count     = $failed.Count
    timed_out_count  = $timedOutCount
    runner_passed    = ($failed.Count -eq 0)
}
$checksArray = @($results | ForEach-Object { $_ })
$report = [pscustomobject]@{
    schema_version  = 1
    tool            = 'run_animation_qualification'
    started_utc     = $startedUtc.ToString('o')
    ended_utc       = $endedUtc.ToString('o')
    duration_s      = [Math]::Round(($endedUtc - $startedUtc).TotalSeconds, 3)
    godot_path      = $godot
    project_path    = $projectRoot
    evidence_dir    = $runDir
    timeout_seconds = $TimeoutSeconds
    checks          = $checksArray
    summary         = $summary
}
$reportPath = Join-Path $runDir 'qualification.json'
$report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $reportPath -Encoding utf8

$summaryLines = @(
    "Animation qualification",
    "Godot: $godot",
    "Project: $projectRoot",
    "Evidence: $runDir",
    "Started: $($report.started_utc)",
    "Ended:   $($report.ended_utc)",
    "",
    ("Checks: {0}  Passed: {1}  Failed: {2}  Timed out: {3}" -f $summary.check_count, $summary.passed_count, $summary.failed_count, $summary.timed_out_count),
    ""
)
foreach ($result in $results) {
    $state = if ($result.passed) { 'PASS' } elseif ($result.timed_out) { 'TIMEOUT' } else { 'FAIL' }
    $summaryLines += ("{0,-8} {1,-28} exit={2} duration={3:n1}s" -f $state, $result.name, $result.exit_code, $result.duration_s)
}
$summaryLines | Set-Content -LiteralPath (Join-Path $runDir 'summary.txt') -Encoding utf8
Write-Host ""
Write-Host ("Qualification: {0}/{1} passed, {2} failed, {3} timed out" -f `
    $summary.passed_count, $summary.check_count, $summary.failed_count, $summary.timed_out_count)
Write-Host ("Evidence: {0}" -f $runDir)

exit $(if ($summary.runner_passed) { 0 } else { 1 })
