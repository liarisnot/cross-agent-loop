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
$PSNativeCommandUseErrorActionPreference = $false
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
$script:FilesSchema = Join-Path $script:SkillDir 'schemas/files.schema.json'

function Out-LightCycleOk([hashtable]$h) {
    $h['ok'] = $true
    $h | ConvertTo-Json -Compress -Depth 10
    exit 0
}

function Out-LightCycleFail([string]$msg, [hashtable]$Extra) {
    $h = @{ ok = $false; error = $msg }
    if ($Extra) {
        foreach ($key in $Extra.Keys) {
            $h[$key] = $Extra[$key]
        }
    }
    $h | ConvertTo-Json -Compress -Depth 10
    exit 1
}

function Stop-ProcessTree {
    param([int]$ProcessId)
    try {
        $p = [Diagnostics.Process]::GetProcessById($ProcessId)
    } catch [ArgumentException] {
        return
    }
    try {
        $p.Kill($true)
    } catch [InvalidOperationException] {
    }
    $null = $p.WaitForExit(10000)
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

function Get-CycleMergeTarget {
    param([Parameter(Mandatory)][object]$Cycle)
    $prop = $Cycle.PSObject.Properties['target']
    if ($null -ne $prop -and -not [string]::IsNullOrWhiteSpace([string]$prop.Value)) {
        return ([string]$prop.Value).Trim()
    }
    return 'main'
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
        try {
            $target = Resolve-MergeTarget -Repository $Repository
        } catch {
            $msg = $_.Exception.Message
            if ($msg -cmatch '^not on main or a base branch: ') {
                throw 'not on main'
            }
            throw
        }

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
                $baseSha = @(Invoke-GitRepo $Repository 'rev-parse' $target)[0]
                & git -C $Repository branch $fixBranch $target 2>&1 | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'git branch failed' }
                $createdBranch = $true

                if ($target -ceq 'main') {
                    $cycle = [ordered]@{
                        name           = $Name
                        branch         = $fixBranch
                        baseSha        = $baseSha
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
                } else {
                    $cycle = [ordered]@{
                        name           = $Name
                        branch         = $fixBranch
                        baseSha        = $baseSha
                        target         = $target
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
                }
                Write-Cycle -Repository $Repository -Name $Name -Cycle ([pscustomobject]$cycle)
            } finally {
                Exit-WorkLock -Path $cycleLock
            }

            Out-LightCycleOk @{
                name    = $Name
                phase   = 'checklist'
                branch  = $fixBranch
                baseSha = $baseSha
                target  = $target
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
        target         = Get-CycleMergeTarget $Cycle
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

function Get-ReviewVerdict {
    param(
        [string]$Path,
        [string[]]$Lines
    )
    $fileLines = @()
    if ($PSBoundParameters.ContainsKey('Lines')) {
        $fileLines = @($Lines)
    } else {
        $fileLines = @(Get-Content -LiteralPath $Path)
    }

    $featureRe = '^\s*REALLY-A-FEATURE:\s*(interface|size|trade-off|guard)\b'
    $schemaRe = '^## Verdict:\s*(ready|ready-with-fixes|not-ready)\s*$'
    $textRe = '^VERDICT:\s*(clean|findings)\s*$'
    $anyFeatureRe = '^\s*REALLY-A-FEATURE:'

    foreach ($line in $fileLines) {
        if ($null -eq $line) { continue }
        $text = ([string]$line).TrimEnd("`r")
        if ([regex]::IsMatch($text, $featureRe)) { return 'feature' }
    }

    $schemaValue = $null
    foreach ($line in $fileLines) {
        if ($null -eq $line) { continue }
        $text = ([string]$line).TrimEnd("`r")
        $m = [regex]::Match($text, $schemaRe)
        if ($m.Success) {
            $schemaValue = $m.Groups[1].Value
            break
        }
    }

    $verdict = $null
    if ($null -ne $schemaValue) {
        if ($schemaValue -ceq 'ready') { $verdict = 'clean' } else { $verdict = 'findings' }
    } else {
        $textValue = $null
        foreach ($line in $fileLines) {
            if ($null -eq $line) { continue }
            $text = ([string]$line).TrimEnd("`r")
            $m = [regex]::Match($text, $textRe)
            if ($m.Success) { $textValue = $m.Groups[1].Value }
        }
        if ($null -ne $textValue) { $verdict = $textValue } else { $verdict = 'findings' }
    }

    if ($verdict -ceq 'clean') {
        foreach ($line in $fileLines) {
            if ($null -eq $line) { continue }
            $text = ([string]$line).TrimEnd("`r")
            if ([regex]::IsMatch($text, $anyFeatureRe)) { return 'findings' }
        }
    }
    return $verdict
}

function Get-ObjectProperty {
    param(
        [object]$Object,
        [string]$Property
    )
    if ($null -eq $Object) { return $null }
    $prop = $Object.PSObject.Properties[$Property]
    if ($null -eq $prop) { return $null }
    return $prop.Value
}

function Read-RunSummary {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw 'summary file is missing or unreadable'
    }
    try {
        $text = [IO.File]::ReadAllText($Path)
        $obj = $text | ConvertFrom-Json
        if ($obj -isnot [pscustomobject]) { throw 'not an object' }
        return $obj
    } catch {
        throw 'summary file is missing or unreadable'
    }
}

function Get-NewestRunLogLine {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$TaskId
    )
    $logDir = $env:XAGENT_LOG_DIR
    if ([string]::IsNullOrWhiteSpace($logDir)) {
        if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) { return $null }
        $logDir = Join-Path $env:LOCALAPPDATA 'xagent'
    }
    $logPath = Join-Path $logDir 'runs.jsonl'
    if (-not (Test-Path -LiteralPath $logPath -PathType Leaf)) { return $null }

    $wantRepo = [IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $latest = $null
    foreach ($line in [IO.File]::ReadAllLines($logPath)) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $obj = $null
        try {
            $obj = $line | ConvertFrom-Json
        } catch {
            continue
        }
        if ($obj -isnot [pscustomobject]) { continue }
        $tid = Get-ObjectProperty $obj 'taskId'
        if ([string]$tid -cne $TaskId) { continue }
        $repoVal = Get-ObjectProperty $obj 'repo'
        if ([string]::IsNullOrWhiteSpace([string]$repoVal)) { continue }
        try {
            $lineRepo = [IO.Path]::GetFullPath([string]$repoVal).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
        } catch {
            continue
        }
        if (-not $lineRepo.Equals($wantRepo, [StringComparison]::OrdinalIgnoreCase)) { continue }
        $latest = $obj
    }
    return $latest
}

function Get-LightCycleFileHash {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$MissingMessage
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw $MissingMessage }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Assert-ReviewFileInRun {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$TaskId,
        [object]$ReviewFile
    )
    $text = [string]$ReviewFile
    if ([string]::IsNullOrWhiteSpace($text) -or -not (Test-Path -LiteralPath $text -PathType Leaf)) {
        throw 'review file is missing or outside the run folder'
    }
    $runDir = [IO.Path]::GetFullPath((Join-Path $Repository '.xagent' 'runs' $TaskId))
    $full = [IO.Path]::GetFullPath($text)
    $prefix = $runDir.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'review file is missing or outside the run folder'
    }
}

function Get-ChecklistTitle {
    param([Parameter(Mandatory)][string]$Path)
    foreach ($line in @(Get-Content -LiteralPath $Path)) {
        if ($null -eq $line) { continue }
        $text = ([string]$line).TrimEnd("`r")
        if ($text -notmatch '\S') { continue }
        $stripped = [regex]::Replace($text, '^[#\s]+', '')
        return (Limit-CommitMessage $stripped)
    }
    return ''
}

function Add-CycleRun {
    param(
        [Parameter(Mandatory)][object]$Cycle,
        [Parameter(Mandatory)][object]$Run
    )
    $list = [System.Collections.Generic.List[object]]::new()
    if ($null -ne $Cycle.runs) {
        foreach ($existing in @($Cycle.runs)) {
            if ($null -ne $existing) { $list.Add($existing) }
        }
    }
    $list.Add($Run)
    $Cycle.runs = $list.ToArray()
}

function Add-CycleTestEntry {
    param(
        [Parameter(Mandatory)][object]$Cycle,
        [Parameter(Mandatory)][object]$Entry
    )
    $list = [System.Collections.Generic.List[object]]::new()
    if ($null -ne $Cycle.tests) {
        foreach ($existing in @($Cycle.tests)) {
            if ($null -ne $existing) { $list.Add($existing) }
        }
    }
    $list.Add($Entry)
    $Cycle.tests = $list.ToArray()
}

function Invoke-TaskTestCommandInSandbox {
    param(
        [string]$Repository,
        [string]$WorktreePath,
        [string]$FeatureName,
        [string]$TestCommand,
        [int]$TimeoutSec,
        [string]$DelegateScript
    )
    $psi = Get-VerifySandboxProcessStartInfo -DelegateScript $DelegateScript -Repository $Repository `
        -WorktreePath $WorktreePath -FeatureName $FeatureName -TestCommand $TestCommand -TimeoutSec $TimeoutSec
    $grace = 0
    if (-not [int]::TryParse($env:XAGENT_VERIFY_GRACE_SEC, [ref]$grace) -or $grace -le 0) {
        $grace = 300
    }
    $waitMs = [int][Math]::Min(([long]$TimeoutSec + $grace) * 1000, [int]::MaxValue)
    $proc = [Diagnostics.Process]::new()
    $proc.StartInfo = $psi
    $null = $proc.Start()
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()
    $finished = $proc.WaitForExit($waitMs)
    if (-not $finished) {
        Stop-ProcessTree -ProcessId $proc.Id
        return @{
            finished = $false
            stdout   = ''
            raw      = $null
            res      = $null
        }
    }
    $proc.WaitForExit()
    $stdout = $outTask.GetAwaiter().GetResult()
    $jsonObj = Get-DelegateSandboxJsonFromStdout -Stdout $stdout
    if ($null -eq $jsonObj) {
        return @{
            finished = $true
            stdout   = $stdout
            raw      = $null
            res      = $null
        }
    }
    $res = ConvertFrom-DelegateSandboxResult -Obj $jsonObj -TestCommand $TestCommand -TimeoutSec $TimeoutSec
    return @{
        finished = $true
        stdout   = $stdout
        raw      = $jsonObj
        res      = $res
    }
}

function Set-CycleStop {
    param(
        [Parameter(Mandatory)][object]$Cycle,
        [Parameter(Mandatory)][string]$Reason
    )
    $Cycle.phase = 'stopped'
    $Cycle.stop = [pscustomobject]@{
        reason = $Reason
        at     = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
}

function Apply-ModelRunCap {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][object]$Cycle
    )
    $count = Get-RunPromptCount -Repository $Repository -CycleName $Name
    if ($count -ge $MaxModelRuns) {
        Set-CycleStop -Cycle $Cycle -Reason 'model run cap reached'
    }
}

function New-CycleRunRecord {
    param(
        [string]$StepName,
        [string]$RunId,
        [bool]$Ok,
        [object]$ErrorMessage,
        [object]$Agent,
        [object]$Model,
        [object]$Family,
        [object]$Commit,
        [object]$Verdict,
        [object]$ChecklistHash,
        [object]$FilesHash
    )
    if ($Agent -isnot [string]) { $Agent = $null }
    if ($Model -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$Model)) { $Model = $null }
    if ($Family -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$Family)) { $Family = $null }
    if ($Commit -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$Commit)) { $Commit = $null }
    if ($Verdict -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$Verdict)) { $Verdict = $null }
    if ($ChecklistHash -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$ChecklistHash)) { $ChecklistHash = $null }
    if ($FilesHash -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$FilesHash)) { $FilesHash = $null }
    if ($ErrorMessage -isnot [string] -or [string]::IsNullOrWhiteSpace([string]$ErrorMessage)) { $ErrorMessage = $null }
    return [pscustomobject]@{
        step          = $StepName
        runId         = $RunId
        ok            = [bool]$Ok
        error         = $ErrorMessage
        agent         = $Agent
        model         = $Model
        family        = $Family
        commit        = $Commit
        verdict       = $Verdict
        checklistHash = $ChecklistHash
        filesHash     = $FilesHash
        at            = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
}

function Assert-CycleFilePresent {
    param([Parameter(Mandatory)][string]$Repository)
    if ([string]::IsNullOrWhiteSpace($Name) -or -not (Test-CycleName $Name)) { throw 'invalid cycle name' }
    $cyclePath = Join-Path (Get-CycleWorkDir $Repository $Name) 'cycle.json'
    if (-not (Test-Path -LiteralPath $cyclePath -PathType Leaf)) {
        throw "cycle.json is missing or unreadable: $Name"
    }
}

function Invoke-ChecklistReviewRecord {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][object]$Cycle,
        [Parameter(Mandatory)][object]$Summary,
        [Parameter(Mandatory)][string]$Phase
    )
    $taskId = [string](Get-ObjectProperty $Summary 'taskId')
    $reviewFile = Get-ObjectProperty $Summary 'reviewFile'
    Assert-ReviewFileInRun -Repository $Repository -TaskId $taskId -ReviewFile $reviewFile
    $verdict = Get-ReviewVerdict -Path ([string]$reviewFile)
    $work = Get-CycleWorkDir $Repository $Name
    $checklistHash = Get-LightCycleFileHash -Path (Join-Path $work 'checklist.md') -MissingMessage 'checklist.md is missing'
    $filesHash = Get-LightCycleFileHash -Path (Join-Path $work 'files.json') -MissingMessage 'files.json is missing'
    $commit = ([string](Get-ObjectProperty $Summary 'baseSha')).Trim().ToLowerInvariant()
    $Cycle.counters.checklistReviews = [int]$Cycle.counters.checklistReviews + 1
    if ($verdict -ceq 'feature') {
        Set-CycleStop -Cycle $Cycle -Reason 'review verdict: feature'
    } elseif ($verdict -ceq 'clean') {
        $Cycle.phase = 'awaiting-approval'
    } elseif ($Phase -ceq 'checklist') {
        $Cycle.phase = 'checklist-review'
    } else {
        $Cycle.phase = 'awaiting-approval'
    }
    return [pscustomobject]@{
        Verdict        = $verdict
        Commit         = $commit
        ChecklistHash  = $checklistHash
        FilesHash      = $filesHash
    }
}

function Invoke-WorkerRecord {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][object]$Cycle,
        [Parameter(Mandatory)][object]$Summary
    )
    $wt = [string](Get-ObjectProperty $Summary 'worktree')
    if ([string]::IsNullOrWhiteSpace($wt) -or -not (Test-Path -LiteralPath $wt -PathType Container)) {
        throw 'worker worktree is missing'
    }
    $porcelain = @(& git -C $wt status --porcelain 2>&1)
    if ($LASTEXITCODE -ne 0) { throw 'worker worktree is missing' }
    foreach ($line in $porcelain) {
        if ($null -eq $line) { continue }
        if (Test-MergeBlockingPorcelainLine ([string]$line)) {
            throw 'worker worktree has uncommitted changes'
        }
    }
    $headOut = (& git -C $wt rev-parse --verify HEAD 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'git rev-parse HEAD failed' }
    $head = $headOut.ToLowerInvariant()
    if ($head -notmatch '^[0-9a-f]{40}$') { throw 'git rev-parse HEAD failed' }
    $oldRaw = Get-FixBranchSha -Repository $Repository -CycleName $Name
    if ([string]::IsNullOrWhiteSpace([string]$oldRaw)) { throw "branch fix/$Name is missing" }
    $old = ([string]$oldRaw).Trim().ToLowerInvariant()
    $descendant = $false
    if ($head -cne $old) {
        & git -C $Repository merge-base --is-ancestor $old $head 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { $descendant = $true }
    }
    if (-not $descendant) {
        throw "worker head is not a strict descendant of fix/$Name"
    }
    if ([int]$Cycle.counters.workerRuns -ge $MaxWorkerRuns) {
        throw 'worker run cap reached'
    }
    $update = & git -C $Repository update-ref "refs/heads/fix/$Name" $head $old 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) { throw "git update-ref failed: $($update.Trim())" }
    $Cycle.counters.workerRuns = [int]$Cycle.counters.workerRuns + 1
    if ([string]::IsNullOrWhiteSpace([string]$Cycle.workerWorktree)) {
        $Cycle.workerWorktree = $wt
    }
    $Cycle.phase = 'diff-review'
    return [pscustomobject]@{
        Verdict       = $null
        Commit        = $head
        ChecklistHash = $null
        FilesHash     = $null
    }
}

function Invoke-DiffReviewRecord {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][object]$Cycle,
        [Parameter(Mandatory)][object]$Summary,
        [Parameter(Mandatory)][string]$Family
    )
    $tipRaw = Get-FixBranchSha -Repository $Repository -CycleName $Name
    if ([string]::IsNullOrWhiteSpace([string]$tipRaw)) { throw "branch fix/$Name is missing" }
    $tip = ([string]$tipRaw).Trim().ToLowerInvariant()
    $baseSha = ([string](Get-ObjectProperty $Summary 'baseSha')).Trim().ToLowerInvariant()
    if ($baseSha -cne $tip) { throw "diff review is not on the fix/$Name tip" }
    foreach ($run in @($Cycle.runs)) {
        if ($null -eq $run) { continue }
        if ([string]$run.step -ceq 'worker' -and $run.ok -eq $true -and [string]$run.family -ceq $Family) {
            throw "diff review family matches the worker: $Family"
        }
    }
    $taskId = [string](Get-ObjectProperty $Summary 'taskId')
    $reviewFile = Get-ObjectProperty $Summary 'reviewFile'
    Assert-ReviewFileInRun -Repository $Repository -TaskId $taskId -ReviewFile $reviewFile
    $verdict = Get-ReviewVerdict -Path ([string]$reviewFile)
    $Cycle.counters.diffReviews = [int]$Cycle.counters.diffReviews + 1
    if ($verdict -ceq 'feature') {
        Set-CycleStop -Cycle $Cycle -Reason 'review verdict: feature'
    } elseif ($verdict -ceq 'findings') {
        if ([int]$Cycle.counters.workerRuns -lt $MaxWorkerRuns) {
            $Cycle.phase = 'executing'
        } else {
            Set-CycleStop -Cycle $Cycle -Reason 'worker runs exhausted'
        }
    }
    return [pscustomobject]@{
        Verdict       = $verdict
        Commit        = $baseSha
        ChecklistHash = $null
        FilesHash     = $null
    }
}

function Invoke-RecordCycle {
    param([string]$Repository)

    Assert-CycleFilePresent -Repository $Repository

    $stepName = [string]$Step
    if ($stepName -cne 'checklist-review' -and $stepName -cne 'worker' -and $stepName -cne 'diff-review') {
        throw 'invalid step'
    }
    $summary = Read-RunSummary -Path $SummaryFile

    $work = Get-CycleWorkDir $Repository $Name
    $cycleLock = Join-Path $work '.lock'
    Enter-WorkLock -Path $cycleLock -Busy 'another session is working on this cycle'
    $result = $null
    try {
        $cycle = Read-Cycle -Repository $Repository -Name $Name
        $phase = [string]$cycle.phase
        $allowed = $false
        if ($stepName -ceq 'checklist-review') {
            $allowed = ($phase -ceq 'checklist' -or $phase -ceq 'checklist-review')
        } elseif ($stepName -ceq 'worker') {
            $allowed = ($phase -ceq 'executing')
        } else {
            $allowed = ($phase -ceq 'diff-review')
        }
        if (-not $allowed) {
            throw "record -Step $stepName is not allowed in phase $phase"
        }

        $fixSha = Get-FixBranchSha -Repository $Repository -CycleName $Name
        $expected = Get-NextRunId -Cycle $cycle -FixSha $fixSha
        $taskId = [string](Get-ObjectProperty $summary 'taskId')
        if ($taskId -cne $expected) {
            throw "run id is $taskId, expected $expected"
        }
        $runDir = Join-Path $Repository '.xagent' 'runs' $taskId
        if (-not (Test-Path -LiteralPath $runDir -PathType Container)) {
            throw "run folder is missing: $taskId"
        }

        $logLine = Get-NewestRunLogLine -Repository $Repository -TaskId $taskId
        $okVal = Get-ObjectProperty $summary 'ok'
        $timedOut = Get-ObjectProperty $summary 'timedOut'
        $failed = ($okVal -ne $true) -or ($timedOut -eq $true)

        $agent = $null
        $model = $null
        $verdict = $null

        if ($failed) {
            if ($null -ne $logLine) {
                $agent = Get-ObjectProperty $logLine 'agent'
                $model = Get-ObjectProperty $logLine 'model'
            } else {
                $agent = Get-ObjectProperty $summary 'agent'
                $model = $null
            }
            $err = Get-ObjectProperty $summary 'error'
            if ($err -is [string] -and -not [string]::IsNullOrWhiteSpace($err)) {
                $errorMessage = $err
            } elseif ($timedOut -eq $true) {
                $errorMessage = 'timed out'
            } else {
                $errorMessage = $null
            }
            $run = New-CycleRunRecord -StepName $stepName -RunId $taskId -Ok $false -ErrorMessage $errorMessage -Agent $agent -Model $model -Family $null -Commit $null -Verdict $null -ChecklistHash $null -FilesHash $null
            Add-CycleRun -Cycle $cycle -Run $run
            $agent = $run.agent
            $model = $run.model
            Apply-ModelRunCap -Repository $Repository -Cycle $cycle
        } else {
            if ($null -eq $logLine) { throw "no runs.jsonl line for $taskId" }
            $logModelText = [string](Get-ObjectProperty $logLine 'model')
            $sumModelText = [string](Get-ObjectProperty $summary 'model')
            if ($logModelText -cne $sumModelText) {
                throw "model mismatch: summary $sumModelText, runs.jsonl $logModelText"
            }
            $models = Read-ModelsConfig
            if (Test-ModelBlocked -Config $models -Model $logModelText) {
                throw "blocked model: $logModelText"
            }
            $family = Get-RoleFamily -Model $logModelText
            $agent = Get-ObjectProperty $logLine 'agent'
            $model = $logModelText

            if ($stepName -ceq 'checklist-review') {
                $stored = Invoke-ChecklistReviewRecord -Repository $Repository -Cycle $cycle -Summary $summary -Phase $phase
            } elseif ($stepName -ceq 'worker') {
                $stored = Invoke-WorkerRecord -Repository $Repository -Cycle $cycle -Summary $summary
            } else {
                $stored = Invoke-DiffReviewRecord -Repository $Repository -Cycle $cycle -Summary $summary -Family $family
            }
            $verdict = $stored.Verdict
            $run = New-CycleRunRecord -StepName $stepName -RunId $taskId -Ok $true -ErrorMessage $null -Agent $agent -Model $model -Family $family -Commit $stored.Commit -Verdict $verdict -ChecklistHash $stored.ChecklistHash -FilesHash $stored.FilesHash
            Add-CycleRun -Cycle $cycle -Run $run
            $agent = $run.agent
            $model = $run.model
            $verdict = $run.verdict
            Apply-ModelRunCap -Repository $Repository -Cycle $cycle
        }

        Write-Cycle -Repository $Repository -Name $Name -Cycle $cycle
        $fixAfter = Get-FixBranchSha -Repository $Repository -CycleName $Name
        $next = Get-NextRunId -Cycle $cycle -FixSha $fixAfter
        $result = @{
            name      = $Name
            phase     = [string]$cycle.phase
            step      = $stepName
            runId     = $taskId
            verdict   = $verdict
            agent     = $agent
            model     = $model
            nextRunId = $next
        }
    } finally {
        Exit-WorkLock -Path $cycleLock
    }
    Out-LightCycleOk $result
}

function Invoke-ApproveCycle {
    param([string]$Repository)

    Assert-CycleFilePresent -Repository $Repository

    $work = Get-CycleWorkDir $Repository $Name
    $cycleLock = Join-Path $work '.lock'
    Enter-WorkLock -Path $cycleLock -Busy 'another session is working on this cycle'
    $result = $null
    try {
        $cycle = Read-Cycle -Repository $Repository -Name $Name
        if ([string]::IsNullOrWhiteSpace($Quote)) { throw 'quote required' }
        if ([string]$cycle.phase -cne 'awaiting-approval') {
            throw "approve is not allowed in phase $($cycle.phase)"
        }
        $checklistPath = Join-Path $work 'checklist.md'
        $filesPath = Join-Path $work 'files.json'
        $checklistHash = Get-LightCycleFileHash -Path $checklistPath -MissingMessage 'checklist.md is missing'
        $filesHash = Get-LightCycleFileHash -Path $filesPath -MissingMessage 'files.json is missing'
        $last = $null
        foreach ($run in @($cycle.runs)) {
            if ($null -eq $run) { continue }
            if ([string]$run.step -ceq 'checklist-review' -and $run.ok -eq $true) { $last = $run }
        }
        if ($null -eq $last -or [string]$last.checklistHash -cne $checklistHash -or [string]$last.filesHash -cne $filesHash) {
            throw 'checklist or files changed since the last checklist review'
        }
        $filesRaw = [IO.File]::ReadAllText($filesPath)
        if (-not (Test-Json -Json $filesRaw -SchemaFile $script:FilesSchema -ErrorAction SilentlyContinue)) {
            throw 'files.json failed its schema'
        }
        $files = $filesRaw | ConvertFrom-Json
        foreach ($p in @($files.primary)) {
            $text = [string]$p
            if (-not (Test-PrimaryPath $text)) { throw "bad primary path: $text" }
            if (Test-GuardPath -Repository $Repository -Path $text) { throw "guard path: $text" }
        }
        $title = Get-ChecklistTitle -Path $checklistPath
        if ([string]::IsNullOrWhiteSpace($title)) { throw 'checklist title is empty' }
        $cycle.approved = [pscustomobject]@{
            checklistHash = $checklistHash
            filesHash     = $filesHash
            quote         = $Quote
            at            = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        }
        $cycle.title = $title
        $cycle.phase = 'executing'
        Write-Cycle -Repository $Repository -Name $Name -Cycle $cycle
        $result = @{
            name          = $Name
            phase         = 'executing'
            checklistHash = $checklistHash
            title         = $title
        }
    } finally {
        Exit-WorkLock -Path $cycleLock
    }
    Out-LightCycleOk $result
}

function ConvertTo-CycleRepoPath([string]$Path) {
    if ([string]::IsNullOrEmpty($Path)) { return '' }
    $p = $Path.Replace('\', '/')
    while ($p.StartsWith('./')) { $p = $p.Substring(2) }
    return $p
}

function Get-CycleRepoFolder([string]$Path) {
    $norm = ConvertTo-CycleRepoPath $Path
    $i = $norm.LastIndexOf('/')
    if ($i -lt 0) { return '' }
    return $norm.Substring(0, $i)
}

function Test-CycleTestFileName([string]$Path) {
    $norm = ConvertTo-CycleRepoPath $Path
    $name = $norm
    $i = $norm.LastIndexOf('/')
    if ($i -ge 0) { $name = $norm.Substring($i + 1) }
    if ([string]::IsNullOrEmpty($name)) { return $false }
    if ($name.StartsWith('test_', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    if ($name.StartsWith('test-', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    if ($name -match '(?i)_test\.[^./]+$') { return $true }
    if ($name -match '(?i)\.test\.[^./]+$') { return $true }
    if ($name -match '(?i)\.spec\.[^./]+$') { return $true }
    if ($name -match '(?i)\.Tests\.ps1$') { return $true }
    # Camel-case suffix is case-sensitive; a bare test.<ext> or tests.<ext> name is case-insensitive.
    # UserTest.java, FooTests.cs and Test.ps1 are test files; greatest.ps1 and contests.py are not.
    if ($name -match '(?-i)Tests?\.[^./]+$') { return $true }
    if ($name -match '(?i)^tests?\.[^./]+$') { return $true }
    return $false
}

function Test-CyclePrimaryListed {
    param(
        [string]$Path,
        [string[]]$Primary
    )
    $norm = ConvertTo-CycleRepoPath $Path
    foreach ($item in @($Primary)) {
        if ((ConvertTo-CycleRepoPath ([string]$item)) -ieq $norm) { return $true }
    }
    return $false
}

function Test-CycleEnvelopePath {
    param(
        [string]$Path,
        [string[]]$Primary,
        [bool]$Changelog
    )
    $norm = ConvertTo-CycleRepoPath $Path
    if ($Changelog -and ($norm -ieq 'CHANGELOG.md')) { return $true }
    if (-not (Test-CycleTestFileName $norm)) { return $false }
    $folder = Get-CycleRepoFolder $norm
    foreach ($item in @($Primary)) {
        $primaryFolder = Get-CycleRepoFolder (ConvertTo-CycleRepoPath ([string]$item))
        if ($folder -ieq $primaryFolder) { return $true }
        foreach ($sub in @('test', 'tests', 'fixtures')) {
            $want = if ([string]::IsNullOrEmpty($primaryFolder)) { $sub } else { "$primaryFolder/$sub" }
            if ($folder -ieq $want) { return $true }
        }
    }
    return $false
}

function Add-CycleNumstatEntries {
    param(
        [AllowEmptyString()][string]$Text,
        [System.Collections.Generic.List[object]]$Entries
    )
    if ([string]::IsNullOrEmpty($Text)) { return }
    $parts = $Text.Split([char]0)
    $limit = $parts.Length
    if ($limit -gt 0 -and $parts[$limit - 1] -eq '') { $limit-- }
    $i = 0
    while ($i -lt $limit) {
        $field = $parts[$i]
        $tab1 = $field.IndexOf("`t")
        if ($tab1 -lt 0) { throw "bad numstat field" }
        $tab2 = $field.IndexOf("`t", $tab1 + 1)
        if ($tab2 -lt 0) { throw "bad numstat field" }
        $added = $field.Substring(0, $tab1)
        $deleted = $field.Substring($tab1 + 1, $tab2 - $tab1 - 1)
        $path = $field.Substring($tab2 + 1)
        $binary = ($added -eq '-' -or $deleted -eq '-')
        $lines = 0
        if (-not $binary) {
            $nAdded = 0
            $nDeleted = 0
            if (-not [int]::TryParse($added, [ref]$nAdded) -or -not [int]::TryParse($deleted, [ref]$nDeleted)) {
                throw "bad numstat counts"
            }
            $lines = $nAdded + $nDeleted
        }
        if ($path -eq '') {
            if (($i + 2) -ge $limit) { throw "truncated rename" }
            $oldPath = $parts[$i + 1]
            $newPath = $parts[$i + 2]
            $pathList = [System.Collections.Generic.List[string]]::new()
            $pathList.Add($oldPath)
            $pathList.Add($newPath)
            $Entries.Add([pscustomobject]@{
                Lines  = $lines
                Binary = [bool]$binary
                Paths  = $pathList
            })
            $i += 3
        } else {
            $pathList = [System.Collections.Generic.List[string]]::new()
            $pathList.Add($path)
            $Entries.Add([pscustomobject]@{
                Lines  = $lines
                Binary = [bool]$binary
                Paths  = $pathList
            })
            $i += 1
        }
    }
}

function Read-CycleDiffNumstat {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Range
    )
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = 'git'
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $utf8 = [Text.UTF8Encoding]::new($false)
    $psi.StandardOutputEncoding = $utf8
    $psi.StandardErrorEncoding = $utf8
    $psi.WorkingDirectory = $Repository
    foreach ($arg in @('-c', 'core.quotepath=off', '-C', $Repository, 'diff', '--numstat', '-z', '-M', $Range)) {
        [void]$psi.ArgumentList.Add($arg)
    }
    $proc = [Diagnostics.Process]::new()
    $proc.StartInfo = $psi
    [void]$proc.Start()
    try {
        $outTask = $proc.StandardOutput.ReadToEndAsync()
        $errTask = $proc.StandardError.ReadToEndAsync()
        $proc.WaitForExit()
        $stdout = $outTask.GetAwaiter().GetResult()
        $stderr = $errTask.GetAwaiter().GetResult()
        $code = $proc.ExitCode
    } finally {
        $proc.Dispose()
    }
    if ($code -ne 0) {
        Write-Output -NoEnumerate ([pscustomobject]@{ Ok = $false; Error = ([string]$stderr).Trim(); Entries = @() })
        return
    }
    $entries = [System.Collections.Generic.List[object]]::new()
    try {
        Add-CycleNumstatEntries -Text ([string]$stdout) -Entries $entries
    } catch {
        Write-Output -NoEnumerate ([pscustomobject]@{ Ok = $false; Error = $_.Exception.Message; Entries = $entries })
        return
    }
    Write-Output -NoEnumerate ([pscustomobject]@{ Ok = $true; Error = ''; Entries = $entries })
}

function Stop-MergeCheck {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][object]$Cycle,
        [Parameter(Mandatory)][string]$Message
    )
    Set-CycleStop -Cycle $Cycle -Reason $Message
    Write-Cycle -Repository $Repository -Name $Name -Cycle $Cycle
    throw $Message
}

function Invoke-MergeCycle {
    param([string]$Repository)

    Assert-CycleFilePresent -Repository $Repository

    $workLock = Join-Path $Repository '.xagent' 'work.lock'
    Enter-WorkLock -Path $workLock -Busy 'another session is working in this repo'
    $result = $null
    try {
        $work = Get-CycleWorkDir $Repository $Name
        $cycleLock = Join-Path $work '.lock'
        Enter-WorkLock -Path $cycleLock -Busy 'another session is working on this cycle'
        try {
            $cycle = Read-Cycle -Repository $Repository -Name $Name
            $phase = [string]$cycle.phase
            if ($phase -cne 'diff-review') {
                throw "merge check 1: phase is $phase"
            }

            $expected = Get-CycleMergeTarget $cycle
            $head = @(Invoke-GitRepo $Repository 'rev-parse' '--abbrev-ref' 'HEAD')[0]
            if ([string]$head -cne $expected) {
                if ($expected -ceq 'main') {
                    Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 1: not on main'
                } else {
                    Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message "merge check 1: not on ${expected}: $head"
                }
            }
            & git -C $Repository rev-parse -q --verify MERGE_HEAD 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 1: a merge is in progress'
            }
            if (-not (Test-TreeClean $Repository)) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 1: working tree is not clean'
            }

            $checklistPath = Join-Path $work 'checklist.md'
            $filesPath = Join-Path $work 'files.json'
            $checklistHash = Get-LightCycleFileHash -Path $checklistPath -MissingMessage 'checklist.md is missing'
            $filesHash = Get-LightCycleFileHash -Path $filesPath -MissingMessage 'files.json is missing'
            $approved = $cycle.approved
            $hashesMatch = $false
            if ($null -ne $approved) {
                $storedChecklist = ([string]$approved.checklistHash).Trim()
                $storedFiles = ([string]$approved.filesHash).Trim()
                if ($checklistHash -eq $storedChecklist -and $filesHash -eq $storedFiles) { $hashesMatch = $true }
            }
            if (-not $hashesMatch) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 2: checklist or files changed since approve'
            }

            $tipRaw = Get-FixBranchSha -Repository $Repository -CycleName $Name
            $tip = ''
            if (-not [string]::IsNullOrWhiteSpace([string]$tipRaw)) {
                $tip = ([string]$tipRaw).Trim().ToLowerInvariant()
            }
            $lastDiff = $null
            foreach ($run in @($cycle.runs)) {
                if ($null -eq $run) { continue }
                if ([string]$run.step -ceq 'diff-review' -and $run.ok -eq $true) { $lastDiff = $run }
            }
            $diffCommit = ''
            $diffVerdict = ''
            $diffFamily = ''
            if ($null -ne $lastDiff) {
                $diffCommit = ([string]$lastDiff.commit).Trim().ToLowerInvariant()
                $diffVerdict = [string]$lastDiff.verdict
                $diffFamily = [string]$lastDiff.family
            }
            if ($null -eq $lastDiff -or $diffVerdict -cne 'clean' -or $diffCommit -cne $tip) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 3: no clean diff review on the fix tip'
            }
            foreach ($run in @($cycle.runs)) {
                if ($null -eq $run) { continue }
                if ([string]$run.step -ceq 'worker' -and $run.ok -eq $true -and [string]$run.family -ceq $diffFamily) {
                    Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 3: diff review family matches a worker'
                }
            }

            $lastTest = $null
            foreach ($te in @($cycle.tests)) {
                if ($null -ne $te) { $lastTest = $te }
            }
            $testOk = $false
            if ($null -ne $lastTest) {
                $testCommit = ([string]$lastTest.commit).Trim().ToLowerInvariant()
                $testStatus = [string]$lastTest.status
                $testExit = $lastTest.exitCode
                if ($testCommit -ceq $tip -and $testStatus -ceq 'ran' -and $null -ne $testExit -and [int]$testExit -eq 0) {
                    $testOk = $true
                }
            }
            if (-not $testOk) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 4: no passing test on the fix tip'
            }

            $files = [IO.File]::ReadAllText($filesPath) | ConvertFrom-Json
            $primary = [System.Collections.Generic.List[string]]::new()
            $primaryProp = $files.PSObject.Properties['primary']
            if ($null -ne $primaryProp -and $null -ne $primaryProp.Value) {
                foreach ($item in @($primaryProp.Value)) {
                    if ($null -ne $item) { $primary.Add([string]$item) }
                }
            }
            $primaryPaths = $primary.ToArray()
            $changelogOn = $false
            $changelogProp = $files.PSObject.Properties['changelog']
            if ($null -ne $changelogProp -and $changelogProp.Value -eq $true) { $changelogOn = $true }

            $baseSha = ([string]$cycle.baseSha).Trim()
            $range = "${baseSha}...fix/$Name"
            $parsed = Read-CycleDiffNumstat -Repository $Repository -Range $range
            if (-not $parsed.Ok) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message "merge check 5: git diff failed: $($parsed.Error)"
            }

            $envelopeLines = 0
            $totalLines = 0
            $sawChangelog = $false
            $diffEntries = $parsed.Entries
            foreach ($entry in $diffEntries) {
                if ($null -eq $entry) { continue }
                $totalLines += [int]$entry.Lines
                $countsEnvelope = $false
                foreach ($path in @($entry.Paths)) {
                    $norm = ConvertTo-CycleRepoPath ([string]$path)
                    if ($norm -ieq 'CHANGELOG.md') { $sawChangelog = $true }
                    $isPrimary = Test-CyclePrimaryListed -Path $norm -Primary $primaryPaths
                    if ($entry.Binary -and -not $isPrimary) {
                        Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message "merge check 5: binary file not in primary: $norm"
                    }
                    if (-not $isPrimary -and -not (Test-CycleEnvelopePath -Path $norm -Primary $primaryPaths -Changelog $changelogOn)) {
                        Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message "merge check 5: path outside the envelope: $norm"
                    }
                    if (-not $isPrimary) { $countsEnvelope = $true }
                }
                if ($countsEnvelope) { $envelopeLines += [int]$entry.Lines }
            }
            if ($envelopeLines -gt $MaxEnvelopeLines) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message "merge check 6: envelope has $envelopeLines changed lines (max $MaxEnvelopeLines)"
            }
            if ($changelogOn -and -not $sawChangelog) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 7: CHANGELOG.md did not change'
            }
            foreach ($entry in $diffEntries) {
                if ($null -eq $entry) { continue }
                foreach ($path in @($entry.Paths)) {
                    $norm = ConvertTo-CycleRepoPath ([string]$path)
                    if (Test-GuardPath -Repository $Repository -Path $norm) {
                        Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message "merge check 8: guard path: $norm"
                    }
                }
            }
            if ($totalLines -gt $MaxDiffLines) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message "merge check 9: diff has $totalLines changed lines (max $MaxDiffLines)"
            }

            foreach ($run in @($cycle.runs)) {
                if ($null -eq $run) { continue }
                if ([string]$run.verdict -ceq 'feature') {
                    Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 10: a feature verdict was recorded'
                }
            }
            if ([int]$cycle.counters.checklistReviews -gt $MaxChecklistReviews) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 10: checklistReviews over its cap'
            }
            if ([int]$cycle.counters.workerRuns -gt $MaxWorkerRuns) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 10: workerRuns over its cap'
            }
            if ([int]$cycle.counters.diffReviews -gt $MaxDiffReviews) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 10: diffReviews over its cap'
            }
            $promptCount = Get-RunPromptCount -Repository $Repository -CycleName $Name
            if ($promptCount -gt $MaxModelRuns) {
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message 'merge check 10: prompt count over its cap'
            }

            $title = [string]$cycle.title
            $merged = Invoke-MergeNoFfOrAbort -Repository $Repository -Branch "fix/$Name" -Message "fix(${Name}): $title" -Trailer "Xagent-Cycle: $Name"
            if (-not $merged.ok) {
                $conflictNames = [System.Collections.Generic.List[string]]::new()
                foreach ($item in @($merged.conflicts)) {
                    if ($null -eq $item) { continue }
                    $text = ([string]$item).Trim()
                    if ($text) { $conflictNames.Add($text) }
                }
                if ($conflictNames.Count -gt 0) {
                    $reason = 'merge conflict in ' + ($conflictNames -join ', ')
                } else {
                    $reason = "git merge failed: $([string]$merged.output)".Trim()
                }
                Stop-MergeCheck -Repository $Repository -Cycle $cycle -Message $reason
            }

            $cycle.phase = 'merged'
            Write-Cycle -Repository $Repository -Name $Name -Cycle $cycle
            $branchLines = & git -C $Repository branch -d "fix/$Name" 2>&1
            $branchCode = $LASTEXITCODE
            $result = @{
                name     = $Name
                phase    = 'merged'
                mergeSha = ([string]$merged.mergeSha).Trim()
            }
            if ($branchCode -ne 0) {
                $result['warning'] = "git branch -d failed: $((($branchLines | Out-String).Trim()))"
            }
        } finally {
            Exit-WorkLock -Path $cycleLock
        }
    } finally {
        Exit-WorkLock -Path $workLock
    }
    Out-LightCycleOk $result
}

function Invoke-TestCycle {
    param([string]$Repository)

    Assert-CycleFilePresent -Repository $Repository

    $work = Get-CycleWorkDir $Repository $Name
    $cycleLock = Join-Path $work '.lock'
    Enter-WorkLock -Path $cycleLock -Busy 'another session is working on this cycle'
    try {
        $cycle = Read-Cycle -Repository $Repository -Name $Name
        $phase = [string]$cycle.phase
        if ($phase -cne 'diff-review') {
            throw "test is not allowed in phase $phase"
        }

        $tipRaw = Get-FixBranchSha -Repository $Repository -CycleName $Name
        if ([string]::IsNullOrWhiteSpace([string]$tipRaw)) { throw "branch fix/$Name is missing" }
        $tip = ([string]$tipRaw).Trim().ToLowerInvariant()

        $wt = [string]$cycle.workerWorktree
        if ([string]::IsNullOrWhiteSpace($wt) -or -not (Test-Path -LiteralPath $wt -PathType Container)) {
            throw 'worker worktree is missing'
        }

        $porcelain = @(& git -c core.quotepath=off -C $wt status --porcelain --untracked-files=all 2>&1)
        if ($LASTEXITCODE -ne 0) { throw 'worker worktree is missing' }
        foreach ($line in $porcelain) {
            if ($null -eq $line) { continue }
            if (Test-MergeBlockingPorcelainLine ([string]$line)) {
                throw 'worker worktree dirty'
            }
        }

        $wtHeadOut = (& git -C $wt rev-parse HEAD 2>&1 | Out-String).Trim()
        if ($LASTEXITCODE -ne 0) { throw 'worker worktree is not at the fix/<name> tip' }
        $wtHead = $wtHeadOut.ToLowerInvariant()
        if ($wtHead -cne $tip) { throw "worker worktree is not at the fix/$Name tip" }

        foreach ($te in @($cycle.tests)) {
            if ($null -eq $te) { continue }
            $c = [string]$te.commit
            if ($c.Length -gt 0 -and $c.Trim().ToLowerInvariant() -ceq $tip) {
                throw "a test result for $tip already exists"
            }
        }

        $filesPath = Join-Path $work 'files.json'
        if (-not (Test-Path -LiteralPath $filesPath -PathType Leaf)) {
            throw 'files.json is missing'
        }
        $filesRaw = [IO.File]::ReadAllText($filesPath)
        if (-not (Test-Json -Json $filesRaw -SchemaFile $script:FilesSchema -ErrorAction SilentlyContinue)) {
            throw 'files.json failed its schema'
        }
        $files = $filesRaw | ConvertFrom-Json
        $testCmd = [string]$files.test
        if ([string]::IsNullOrWhiteSpace($testCmd)) {
            throw 'files.json test command is empty'
        }

        if (-not [string]::IsNullOrWhiteSpace($env:XAGENT_DELEGATE_SCRIPT)) {
            $delegatePath = [IO.Path]::GetFullPath($env:XAGENT_DELEGATE_SCRIPT)
        } else {
            $delegatePath = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../delegate/scripts/delegate.ps1'))
        }
        if (-not (Test-Path -LiteralPath $delegatePath)) {
            throw "delegate.ps1 not found: $delegatePath"
        }

        $sandbox = Invoke-TaskTestCommandInSandbox -Repository $Repository -WorktreePath $wt `
            -FeatureName '' -TestCommand $testCmd -TimeoutSec $TestTimeoutSec -DelegateScript $delegatePath

        if (-not $sandbox.finished) {
            Out-LightCycleFail 'sandbox: delegate.ps1 did not finish'
        }
        $raw = $sandbox.raw
        if ($null -eq $raw) {
            Out-LightCycleFail 'sandbox: delegate.ps1 printed no JSON'
        }
        $res = $sandbox.res

        if ($raw.ok -eq $false) {
            $err = ''
            if ($null -ne $raw.PSObject.Properties['error']) {
                $err = [string]$raw.error
            }
            if ([string]::IsNullOrWhiteSpace($err)) {
                $err = 'sandbox: delegate.ps1 reported ok false'
            }
            Out-LightCycleFail $err
        }

        $st = ''
        if ($null -ne $raw.PSObject.Properties['status']) {
            $st = [string]$raw.status
        }

        if ($st -ceq 'environment-missing') {
            $proposal = $null
            if ($null -ne $raw.PSObject.Properties['proposal']) {
                $proposal = $raw.proposal
            }
            Out-LightCycleFail 'environment-missing' @{ proposal = $proposal }
        }

        $storedStatus = $null
        $storedExit = $null
        $passed = $false
        if ($st -ceq 'ran') {
            $storedStatus = 'ran'
            $storedExit = 0
            if ($null -ne $raw.PSObject.Properties['exitCode']) {
                $storedExit = [int]$raw.exitCode
            }
            $passed = ($storedExit -eq 0)
        } elseif ($st -ceq 'timeout') {
            $storedStatus = 'timeout'
            $storedExit = $null
            $passed = $false
        } else {
            Out-LightCycleFail "delegate.ps1 returned status $st"
        }

        $entry = [pscustomobject]@{
            commit   = $tip
            status   = $storedStatus
            exitCode = $storedExit
            at       = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        }
        Add-CycleTestEntry -Cycle $cycle -Entry $entry
        $cycle.counters.tests = [int]$cycle.counters.tests + 1

        if ($passed) {
            # stays diff-review
        } elseif ([int]$cycle.counters.workerRuns -lt $MaxWorkerRuns) {
            $cycle.phase = 'executing'
        } else {
            Set-CycleStop -Cycle $cycle -Reason 'test failed and worker runs exhausted'
        }

        Write-Cycle -Repository $Repository -Name $Name -Cycle $cycle
        Out-LightCycleOk @{
            name     = $Name
            phase    = [string]$cycle.phase
            status   = $storedStatus
            exitCode = $storedExit
            commit   = $tip
            passed   = $passed
            tail     = [string]$res.tail
        }
    } finally {
        Exit-WorkLock -Path $cycleLock
    }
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
            Invoke-RecordCycle $repoRoot
        }
        'approve' {
            Invoke-ApproveCycle $repoRoot
        }
        'test' {
            Invoke-TestCycle $repoRoot
        }
        'merge' {
            Invoke-MergeCycle $repoRoot
        }
        default {
            throw "unknown subcommand: $Subcommand"
        }
    }
} catch {
    Out-LightCycleFail $_.Exception.Message
}