#Requires -Version 7.4

param(
    [Parameter(Position = 0)]
    [string]$Subcommand,
    [string]$Repo,
    [string]$Name,
    [string]$Step,
    [string]$SummaryFile,
    [string]$Quote,
    [string]$Reason
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$OutputEncoding = [Text.UTF8Encoding]::new($false)

$MaxChecklistReviews = 2
$MaxWorkerRuns = 3
$MaxDiffReviews = 3
$MaxModelRuns = 12
$WorkerTimeoutSec = 1200
$TestTimeoutSec = 900
$MaxEnvelopeLines = 200
$MaxDiffLines = 600
$GuardPaths = @(
    'skills/light-cycle/'
    'skills/feature/scripts/'
    'skills/delegate/scripts/'
    'skills/delegate/models.json'
    'skills/delegate/review.schema.json'
    'skills/delegate/personas/light-checklist-standard.md'
    'skills/delegate/personas/light-diff-standard.md'
)

$null = Import-Module ([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../feature/scripts/WorkGuard.psm1'))) -Force -ErrorAction Stop -WarningAction SilentlyContinue
$null = Import-Module ([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../delegate/scripts/Roles.psm1'))) -Force -ErrorAction Stop -WarningAction SilentlyContinue

$script:SkillDir = Split-Path $PSScriptRoot -Parent
$script:CycleSchema = Join-Path $script:SkillDir 'schemas/cycle.schema.json'

function Out-LightCycleOk([hashtable]$h) {
    $h['ok'] = $true
    $h | ConvertTo-Json -Compress -Depth 10
    exit 0
}

function Out-LightCycleFail([string]$msg) {
    @{ ok = $false; error = $msg } | ConvertTo-Json -Compress
    exit 1
}

function Get-CycleWorkDir {
    param(
        [string]$Repository,
        [string]$CycleName
    )
    return Join-Path $Repository '.xagent' 'light-cycle' $CycleName
}

function Get-RunFolderNames([string]$CycleName) {
    return @(
        "lc-$CycleName-c1"
        "lc-$CycleName-c2"
        "lc-$CycleName-w"
        "lc-$CycleName-d1"
        "lc-$CycleName-d2"
        "lc-$CycleName-d3"
    )
}

function Test-PrimaryPath {
    param([string]$Path)
    if ([string]::IsNullOrEmpty($Path)) { return $false }
    if ($Path.StartsWith('/')) { return $false }
    if ($Path.Contains('\')) { return $false }
    if ($Path -cmatch '^[A-Za-z]:') { return $false }
    if ($Path.Contains('*') -or $Path.Contains('?') -or $Path.Contains('[') -or $Path.Contains(']')) { return $false }
    $segments = $Path.Split('/', [StringSplitOptions]::RemoveEmptyEntries)
    if ($segments -contains '..') { return $false }
    if ($Path.EndsWith('/')) { return $false }
    return $true
}

function Test-GuardPath {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Path
    )
    $norm = $Path.Replace('\', '/').TrimStart('/')
    foreach ($guard in $GuardPaths) {
        $g = $guard.Replace('\', '/')
        $fullGuard = Join-Path $Repository ($g.TrimEnd('/'))
        if ($g.EndsWith('/')) {
            if (-not (Test-Path -LiteralPath $fullGuard)) { continue }
            $prefix = $g.TrimEnd('/')
            if ($norm.Length -eq $prefix.Length -and $norm -ieq $prefix) { return $true }
            if ($norm.Length -gt $prefix.Length -and $norm.StartsWith("$prefix/", [StringComparison]::OrdinalIgnoreCase)) { return $true }
        } else {
            if (-not (Test-Path -LiteralPath $fullGuard)) { continue }
            if ($norm -ieq $g) { return $true }
        }
    }
    return $false
}

function Get-RunPromptCount {
    param(
        [string]$Repository,
        [string]$CycleName
    )
    $count = 0
    $runsRoot = Join-Path $Repository '.xagent' 'runs'
    foreach ($folder in @(Get-RunFolderNames $CycleName)) {
        $dir = Join-Path $runsRoot $folder
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        $count += @(Get-ChildItem -LiteralPath $dir -File -Filter '*.prompt.txt' -ErrorAction SilentlyContinue).Count
    }
    return $count
}

function Get-FixBranchSha {
    param(
        [string]$Repository,
        [string]$CycleName
    )
    $branch = "fix/$CycleName"
    $sha = & git -C $Repository rev-parse -q $branch 2>&1
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($sha)) { return $null }
    return [string]$sha
}

function Get-NextRunId {
    param(
        [object]$Cycle,
        [string]$FixSha
    )
    $name = $Cycle.name
    switch ($Cycle.phase) {
        'checklist' { return "lc-$name-c1" }
        'checklist-review' { return "lc-$name-c2" }
        'awaiting-approval' { return $null }
        'executing' { return "lc-$name-w" }
        'diff-review' {
            if ([string]::IsNullOrWhiteSpace($FixSha)) { return $null }
            $k = 0
            if ($Cycle.runs) {
                foreach ($run in @($Cycle.runs)) {
                    if ($run.step -ceq 'diff-review' -and $run.ok -eq $true) {
                        $k++
                        if ($run.commit -ceq $FixSha) {
                            return $null
                        }
                    }
                }
            }
            return "lc-$name-d$($k + 1)"
        }
        default { return $null }
    }
}

function Format-CycleTimestamp([object]$Value) {
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) {
        return $Value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
    if ($Value -is [string] -and $Value -match '^\d{4}-\d{2}-\d{2}T') {
        return ([datetime]$Value).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
    return $Value
}

function Normalize-CycleTimestamps([object]$Cycle) {
    if ($Cycle.stop -and $Cycle.stop.PSObject.Properties['at']) {
        $Cycle.stop.at = Format-CycleTimestamp $Cycle.stop.at
    }
    if ($Cycle.approved -and $Cycle.approved.PSObject.Properties['at']) {
        $Cycle.approved.at = Format-CycleTimestamp $Cycle.approved.at
    }
    if ($Cycle.runs) {
        foreach ($run in @($Cycle.runs)) {
            if ($run.PSObject.Properties['at']) {
                $run.at = Format-CycleTimestamp $run.at
            }
        }
    }
    if ($Cycle.tests) {
        foreach ($te in @($Cycle.tests)) {
            if ($te.PSObject.Properties['at']) {
                $te.at = Format-CycleTimestamp $te.at
            }
        }
    }
    return $Cycle
}

function Read-Cycle {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Name
    )
    $path = Join-Path (Get-CycleWorkDir $Repository $Name) 'cycle.json'
    if (-not (Test-Path -LiteralPath $path)) {
        throw "cycle.json is missing or unreadable: $Name"
    }
    try {
        $text = [IO.File]::ReadAllText($path)
        $obj = $text | ConvertFrom-Json
        if ($null -eq $obj) { throw 'not an object' }
        $json = $obj | ConvertTo-Json -Depth 10
        if (-not (Test-Json -Json $json -SchemaFile $script:CycleSchema -ErrorAction SilentlyContinue)) {
            throw 'schema failed'
        }
        return $obj
    } catch {
        throw "cycle.json is missing or unreadable: $Name"
    }
}

function Write-Cycle {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][object]$Cycle
    )
    $Cycle = Normalize-CycleTimestamps $Cycle
    $json = $Cycle | ConvertTo-Json -Depth 10
    if (-not (Test-Json -Json $json -SchemaFile $script:CycleSchema -ErrorAction SilentlyContinue)) {
        throw 'cycle.json failed its schema'
    }
    $work = Get-CycleWorkDir $Repository $Name
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    $path = Join-Path $work 'cycle.json'
    [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false))
}

function Invoke-StartCycle {
    param([string]$Repository)

    if ([string]::IsNullOrWhiteSpace($Name)) { throw 'invalid cycle name' }
    if (-not (Test-CycleName $Name)) { throw 'invalid cycle name' }

    $workLock = Join-Path $Repository '.xagent' 'work.lock'
  Enter-WorkLock -Path $workLock -Busy 'another session is working in this repo'
    try {
        if (-not (Test-TreeClean $Repository)) { throw 'working tree is not clean' }
        $branch = @(Invoke-GitRepo $Repository 'rev-parse' '--abbrev-ref' 'HEAD')[0]
        if ($branch -cne 'main') { throw 'not on main' }

        $fixBranch = "fix/$Name"
        & git -C $Repository show-ref --verify --quiet "refs/heads/$fixBranch" 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { throw "branch fix/$Name already exists" }

        $work = Get-CycleWorkDir $Repository $Name
        if (Test-Path -LiteralPath $work) { throw "cycle folder already exists: $Name" }

        $runsRoot = Join-Path $Repository '.xagent' 'runs'
        foreach ($folder in @(Get-RunFolderNames $Name)) {
            $runDir = Join-Path $runsRoot $folder
            if (Test-Path -LiteralPath $runDir) {
                throw "run folder already exists: $folder"
            }
        }

        $inProg = @(Get-InProgressFeatures $Repository)
        if ($inProg.Count -gt 0) {
            throw "a feature is in progress: $($inProg[0].name)"
        }

        $open = @(Get-OpenCycles -Repository $Repository)
        if ($open.Count -gt 0) {
            throw "a light cycle is open: $($open[0].name) ($($open[0].phase))"
        }

        $createdBranch = $false
        $createdWork = $false
        try {
            New-Item -ItemType Directory -Force -Path $work | Out-Null
            $createdWork = $true
            $cycleLock = Join-Path $work '.lock'
            Enter-WorkLock -Path $cycleLock -Busy 'another session is working on this cycle'
            try {
                $mainSha = @(Invoke-GitRepo $Repository 'rev-parse' 'main')[0]
                & git -C $Repository branch $fixBranch main 2>&1 | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'git branch failed' }
                $createdBranch = $true

                $cycle = [ordered]@{
                    name           = $Name
                    branch         = $fixBranch
                    baseSha        = $mainSha
                    phase          = 'checklist'
                    title          = $null
                    workerWorktree = $null
                    stop           = $null
                    approved       = $null
                    counters       = @{
                        checklistReviews = 0
                        workerRuns       = 0
                        diffReviews      = 0
                        tests            = 0
                    }
                    runs           = @()
                    tests          = @()
                }
                Write-Cycle -Repository $Repository -Name $Name -Cycle ([pscustomobject]$cycle)
            } finally {
                Exit-WorkLock -Path $cycleLock
            }

            Out-LightCycleOk @{
                name    = $Name
                phase   = 'checklist'
                branch  = $fixBranch
                baseSha = $mainSha
            }
        } catch {
            if ($createdBranch) {
                & git -C $Repository branch -D $fixBranch 2>&1 | Out-Null
            }
            if ($createdWork -and (Test-Path -LiteralPath $work)) {
                Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
            }
            throw
        }
    } finally {
        Exit-WorkLock -Path $workLock
    }
}

function New-StatusCycleItem {
    param(
        [string]$Repository,
        [string]$FolderName,
        [object]$Cycle
    )
    $fixSha = Get-FixBranchSha -Repository $Repository -CycleName $FolderName
    if ([string]::IsNullOrWhiteSpace($fixSha)) { $fixSha = $null }
    $ww = $Cycle.workerWorktree
    if ($ww -and -not (Test-Path -LiteralPath $ww)) { $ww = $null }
    $runsLeft = [Math]::Max(0, $MaxModelRuns - (Get-RunPromptCount -Repository $Repository -CycleName $FolderName))
    return [ordered]@{
        name           = $FolderName
        phase          = $Cycle.phase
        branch         = $Cycle.branch
        fixSha         = $fixSha
        nextRunId      = Get-NextRunId -Cycle $Cycle -FixSha $fixSha
        counters       = $Cycle.counters
        runsLeft       = $runsLeft
        stop           = $Cycle.stop
        workerWorktree = $ww
    }
}

function Invoke-StatusCycles {
    param([string]$Repository)

    $base = Join-Path $Repository '.xagent' 'light-cycle'
    $items = [System.Collections.Generic.List[object]]::new()
    if (Test-Path -LiteralPath $base) {
        foreach ($dir in @(Get-ChildItem -LiteralPath $base -Directory | Sort-Object Name)) {
            $folder = $dir.Name
            $jsonPath = Join-Path $dir.FullName 'cycle.json'
            if (-not (Test-Path -LiteralPath $jsonPath)) { continue }
            try {
                $cycle = Read-Cycle -Repository $Repository -Name $folder
                $items.Add((New-StatusCycleItem -Repository $Repository -FolderName $folder -Cycle $cycle)) | Out-Null
            } catch {
                $runsLeft = [Math]::Max(0, $MaxModelRuns - (Get-RunPromptCount -Repository $Repository -CycleName $folder))
                $items.Add([ordered]@{
                    name           = $folder
                    phase          = 'unreadable'
                    branch         = $null
                    fixSha         = $null
                    nextRunId      = $null
                    counters       = $null
                    runsLeft       = $runsLeft
                    stop           = $null
                    workerWorktree = $null
                }) | Out-Null
            }
        }
    }
    Out-LightCycleOk @{ cycles = @($items) }
}

function Invoke-StopCycle {
    param([string]$Repository)

    if ([string]::IsNullOrWhiteSpace($Name) -or -not (Test-CycleName $Name)) { throw 'invalid cycle name' }
    if ([string]::IsNullOrWhiteSpace($Reason)) { throw 'reason required' }

    $work = Get-CycleWorkDir $Repository $Name
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    $cycleLock = Join-Path $work '.lock'
    Enter-WorkLock -Path $cycleLock -Busy 'another session is working on this cycle'
    try {
        $cycle = $null
        try {
            $cycle = Read-Cycle -Repository $Repository -Name $Name
        } catch {
            $cycle = $null
        }

        if ($cycle -and $cycle.phase -ceq 'merged') { throw 'cycle is merged' }

        $at = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        $stopObj = @{ reason = $Reason; at = $at }

        if ($null -eq $cycle) {
            $cycle = [pscustomobject][ordered]@{
                name           = $Name
                branch         = "fix/$Name"
                baseSha        = $null
                phase          = 'stopped'
                title          = $null
                workerWorktree = $null
                stop           = $stopObj
                approved       = $null
                counters       = @{
                    checklistReviews = 0
                    workerRuns       = 0
                    diffReviews      = 0
                    tests            = 0
                }
                runs           = @()
                tests          = @()
            }
        } else {
            $cycle.phase = 'stopped'
            $cycle.stop = $stopObj
        }

        Write-Cycle -Repository $Repository -Name $Name -Cycle $cycle
        Out-LightCycleOk @{
            name   = $Name
            phase  = 'stopped'
            reason = $Reason
        }
    } finally {
        Exit-WorkLock -Path $cycleLock
    }
}

function Invoke-NotImplemented([string]$Sub) {
    throw "not implemented: $Sub"
}

try {
    $repoRoot = Resolve-Repository -Repo $Repo -Cwd (Get-Location).Path
    Ensure-XagentExclude $repoRoot

    if ([string]::IsNullOrWhiteSpace($Subcommand)) { throw 'subcommand required' }

    switch ($Subcommand) {
        'start' {
            Invoke-StartCycle $repoRoot
        }
        'status' {
            Invoke-StatusCycles $repoRoot
        }
        'stop' {
            Invoke-StopCycle $repoRoot
        }
        'record' {
            Invoke-NotImplemented 'record'
        }
        'approve' {
            Invoke-NotImplemented 'approve'
        }
        'test' {
            Invoke-NotImplemented 'test'
        }
        'merge' {
            Invoke-NotImplemented 'merge'
        }
        default {
            throw "unknown subcommand: $Subcommand"
        }
    }
} catch {
    Out-LightCycleFail $_.Exception.Message
}