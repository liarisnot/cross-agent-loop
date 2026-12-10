[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$OutputEncoding = [Text.UTF8Encoding]::new($false)

function New-TestRepo {
    $dir = Join-Path $TestDrive ("repo-{0}" -f [guid]::NewGuid())
    New-Item -ItemType Directory -Path $dir | Out-Null
    & git -C $dir init -b main 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'git init failed' }
    & git -C $dir config user.name test
    & git -C $dir config user.email test@example.invalid
    & git -C $dir config commit.gpgsign false
    & git -C $dir config core.autocrlf false
    Set-Content -LiteralPath (Join-Path $dir 'README.md') -Value 'test' -NoNewline
    & git -C $dir add README.md 2>&1 | Out-Null
    & git -C $dir commit -m 'init' 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'git commit failed' }
    return $dir
}

function New-BaseBranchRepo {
    param(
        [switch]$BriefOnly,
        [switch]$FinishedFeature,
        [switch]$Delivered,
        [switch]$HandMerged,
        [switch]$NoFf,
        [switch]$KeepFeatureBranch
    )
    if ($Delivered -and $HandMerged) { throw 'cannot combine -Delivered and -HandMerged' }
    if ($BriefOnly -and $FinishedFeature) { throw 'cannot combine -BriefOnly and -FinishedFeature' }

    $repo = New-TestRepo
    & git -C $repo branch auto-reviewer main 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'git branch auto-reviewer failed' }

    if ($BriefOnly) {
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git switch auto-reviewer failed' }
        $briefDir = Join-Path $repo 'docs/briefs'
        New-Item -ItemType Directory -Force -Path $briefDir | Out-Null
        [IO.File]::WriteAllText((Join-Path $briefDir 'scoring.md'), "Base: auto-reviewer`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add -- docs/briefs/scoring.md 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git add brief failed' }
        & git -C $repo commit -m 'brief scoring' 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git commit brief failed' }
        & git -C $repo switch main 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git switch main failed' }
    } elseif ($FinishedFeature) {
        & git -C $repo switch -c feature/queue auto-reviewer 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git switch feature/queue failed' }
        # The work commit signed off on: not in main until auto-reviewer is delivered.
        $designDir = Join-Path $repo 'docs/designs'
        New-Item -ItemType Directory -Force -Path $designDir | Out-Null
        [IO.File]::WriteAllText((Join-Path $designDir 'queue.md'), "# queue`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add -- docs/designs/queue.md 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git add design failed' }
        & git -C $repo commit -m 'feature(queue): work' 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git commit design failed' }
        $signedOffSha = @(& git -C $repo rev-parse 'HEAD')[0]
        if ($signedOffSha -notmatch '^[0-9a-f]{40}$') { throw "signed-off sha is not 40 hex: $signedOffSha" }
        $featDir = Join-Path $repo 'docs/features/queue'
        New-Item -ItemType Directory -Force -Path $featDir | Out-Null
        $feature = [pscustomobject]@{
            name      = 'queue'
            stage     = 'signoff'
            checkin   = 'on-problems'
            designDoc = 'docs/designs/queue.md'
            base      = 'auto-reviewer'
            gates     = [pscustomobject]@{
                'signed-off' = [pscustomobject]@{
                    at    = '2026-01-01T00:00:00Z'
                    quote = 'queue signed off'
                    sha   = $signedOffSha
                }
            }
        }
        $featPath = Join-Path $featDir 'feature.json'
        Write-FeatureJsonFileLocal -Path $featPath -Feature $feature
        $json = [IO.File]::ReadAllText($featPath)
        if (-not (Test-Schema -Json $json -SchemaName 'feature')) {
            throw "feature.json does not validate: $json"
        }
        & git -C $repo add -- docs/features/queue/feature.json 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git add feature.json failed' }
        & git -C $repo commit -m 'feature(queue): signoff' 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git commit feature.json failed' }
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git switch auto-reviewer failed' }
        $merged = Invoke-MergeNoFfOrAbort -Repository $repo -Branch 'feature/queue' -Message 'feature(queue): finish'
        if (-not $merged.ok) { throw "finish merge failed: $($merged.output)" }
        if (-not $KeepFeatureBranch) {
            & git -C $repo branch -D feature/queue 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'git branch -D feature/queue failed' }
        }
        & git -C $repo switch main 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git switch main failed' }
    } else {
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git switch auto-reviewer failed' }
        $noteDir = Join-Path $repo 'docs/notes'
        New-Item -ItemType Directory -Force -Path $noteDir | Out-Null
        [IO.File]::WriteAllText((Join-Path $noteDir 'base.md'), "base note`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add -- docs/notes/base.md 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git add note failed' }
        & git -C $repo commit -m 'note base' 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git commit note failed' }
        & git -C $repo switch main 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git switch main failed' }
    }

    if ($Delivered) {
        $tip = @(& git -C $repo rev-parse 'auto-reviewer')[0]
        $deliverMerge = Invoke-MergeNoFfOrAbort -Repository $repo -Branch 'auto-reviewer' -Message 'deliver(auto-reviewer)' -Trailer "Xagent-Delivery: base=auto-reviewer sha=$tip"
        if (-not $deliverMerge.ok) { throw "deliver merge failed: $($deliverMerge.output)" }
    } elseif ($HandMerged) {
        if ($NoFf) {
            & git -C $repo merge --no-ff -m 'merge auto-reviewer' auto-reviewer 2>&1 | Out-Null
        } else {
            & git -C $repo merge --ff-only auto-reviewer 2>&1 | Out-Null
        }
        if ($LASTEXITCODE -ne 0) { throw 'hand merge failed' }
    }

    return $repo
}

function Invoke-Feature {
    param(
        [string[]]$Arguments,
        [string]$WorkingDirectory,
        [string]$ScriptPath = (Join-Path $PSScriptRoot '../scripts/feature.ps1')
    )
    $pushed = $false
    try {
        if ($WorkingDirectory) {
            Push-Location -LiteralPath $WorkingDirectory
            $pushed = $true
        }
        $stderrFile = New-TemporaryFile
        try {
            $stdout = & pwsh -NoProfile -File $ScriptPath @Arguments 2> $stderrFile.FullName
            $exitCode = $LASTEXITCODE
            $stderr = (@(Get-Content -LiteralPath $stderrFile.FullName) -join "`n").TrimEnd()   # -join: an empty file still gives ''
        } finally {
            Remove-Item -LiteralPath $stderrFile.FullName -Force -ErrorAction SilentlyContinue
        }
        $raw = if ($null -eq $stdout) { '' } else { ($stdout | Out-String).TrimEnd() }
        $json = $null
        if ($raw) {
            try { $json = $raw | ConvertFrom-Json } catch { }
        }
        [pscustomobject]@{
            ExitCode = $exitCode
            Json     = $json
            Raw      = $raw
            Stderr   = $stderr
        }
    } finally {
        if ($pushed) { Pop-Location }
    }
}

function Invoke-FeatureInProcess {
    param(
        [string[]]$Arguments,
        [string]$WorkingDirectory,
        [string]$ScriptPath = (Join-Path $PSScriptRoot '../scripts/feature.ps1')
    )
    if (-not $Arguments -or $Arguments.Count -eq 0 -or ($Arguments.Count % 2 -eq 0)) {
        throw 'Invoke-FeatureInProcess: bad arguments'
    }
    $h = @{ Subcommand = $Arguments[0] }
    for ($i = 1; $i -lt $Arguments.Count; $i += 2) {
        $h[$Arguments[$i].TrimStart('-')] = $Arguments[$i + 1]
    }
    $global:LASTEXITCODE = 0
    $pushed = $false
    try {
        Push-Location -LiteralPath $WorkingDirectory
        $pushed = $true
        $out = & $ScriptPath @h
        $code = $LASTEXITCODE
    } finally {
        if ($pushed) { Pop-Location }
    }
    $raw = (@($out) -join "`n").TrimEnd()
    $json = $null
    if ($raw) {
        try { $json = $raw | ConvertFrom-Json } catch { }
    }
    [pscustomobject]@{
        ExitCode = $code
        Json     = $json
        Raw      = $raw
        Stderr   = ''
    }
}

function Get-FeatureFunctionScript {
    param([string[]]$Name)
    $path = Join-Path $PSScriptRoot '../scripts/feature.ps1'
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
    $defs = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
    $parts = [System.Collections.Generic.List[string]]::new()
    foreach ($n in $Name) {
        $found = $defs | Where-Object { $_.Name -ceq $n } | Select-Object -First 1
        if (-not $found) { throw "function not found: $n" }
        $parts.Add($found.Extent.Text)
    }
    return [scriptblock]::Create(($parts -join "`n`n"))
}

function Import-WorkGuard {
    Import-Module (Join-Path $PSScriptRoot '../scripts/WorkGuard.psm1') -Force -ErrorAction Stop -WarningAction SilentlyContinue
}

function Get-SampleSchemaName {
    param([string]$FileName)
    $base = [System.IO.Path]::GetFileNameWithoutExtension($FileName)
    $dash = $base.IndexOf('-')
    if ($dash -gt 0) { return $base.Substring(0, $dash) }
    return $base
}

function Test-Schema {
    param(
        [string]$Json,
        [string]$SchemaName
    )
    $schemaFile = Join-Path $PSScriptRoot "../schemas/$SchemaName.schema.json"
    Test-Json -Json $Json -SchemaFile $schemaFile -ErrorAction SilentlyContinue
}

function Assert-FeatureOk {
    param($Result)
    if ($Result.ExitCode -ne 0 -or -not $Result.Json -or -not $Result.Json.ok) {
        $err = if ($Result.Json) { $Result.Json.error } else { $Result.Raw }
        throw "feature command failed: $err"
    }
    return $Result.Json
}

function New-FeatureAtStage {
    param(
        [string]$Repo,
        [string]$Name,
        [string]$Stage
    )
    $common = @{ '-Repo' = $Repo; '-WorkingDirectory' = $Repo; '-Name' = $Name }
    Assert-FeatureOk (Invoke-FeatureInProcess @('new', '-Name', $Name, '-Repo', $Repo) -WorkingDirectory $Repo)
    if ($Stage -eq 'design') { return }
    if (@('design-review', 'plan', 'build', 'signoff') -contains $Stage) {
        Assert-FeatureOk (Invoke-FeatureInProcess @('stage', '-To', 'design-review', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo)
    }
    if (@('plan', 'build', 'signoff') -contains $Stage) {
        $designPath = Join-Path $Repo "docs/designs/$Name.md"
        New-Item -ItemType Directory -Force (Split-Path $designPath) | Out-Null
        Set-Content -LiteralPath $designPath -Value '# design' -NoNewline
        Assert-FeatureOk (Invoke-FeatureInProcess @('commit-design', '-Section', 'intro', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo)
        Assert-FeatureOk (Invoke-FeatureInProcess @('gate', '-Gate', 'design-locked', '-Quote', 'lock it', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo)
        Assert-FeatureOk (Invoke-FeatureInProcess @('stage', '-To', 'plan', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo)
    }
    if (@('build', 'signoff') -contains $Stage) {
        Assert-FeatureOk (Invoke-FeatureInProcess @('gate', '-Gate', 'plan-approved', '-Quote', 'approve', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo)
        Assert-FeatureOk (Invoke-FeatureInProcess @('stage', '-To', 'build', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo)
    }
    if ($Stage -eq 'signoff') {
        Assert-FeatureOk (Invoke-FeatureInProcess @('stage', '-To', 'signoff', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo)
    }
}

function New-PlanFile {
    param(
        [string]$Path,
        [hashtable]$Plan
    )
    $json = $Plan | ConvertTo-Json -Depth 12
    $json = $json -replace "`r`n", "`n" -replace "`r", "`n"
    if (-not $json.EndsWith("`n")) { $json += "`n" }
    [IO.File]::WriteAllText($Path, $json, [Text.UTF8Encoding]::new($false))
}

function Set-TaskState {
    param(
        [string]$Repo,
        [string]$Name,
        [hashtable]$States,
        [hashtable]$FailureCounts = @{},
        [hashtable]$ExtraFields = @{}
    )
    $dir = Join-Path $Repo ".xagent/features/$Name"
    New-Item -ItemType Directory -Force $dir | Out-Null
    $tasks = [ordered]@{}
    foreach ($id in $States.Keys) {
        $failures = if ($FailureCounts.ContainsKey($id)) { [int]$FailureCounts[$id] } else { 0 }
        $rec = [ordered]@{ status = [string]$States[$id]; failures = $failures }
        if ($ExtraFields.ContainsKey($id)) {
            foreach ($ek in $ExtraFields[$id].Keys) {
                $rec[$ek] = $ExtraFields[$id][$ek]
            }
        }
        $tasks[$id] = $rec
    }
    $body = [ordered]@{
        name          = $Name
        lastReconcile = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        tasks         = $tasks
    }
    $json = $body | ConvertTo-Json -Depth 10
    $json = $json -replace "`r`n", "`n" -replace "`r", "`n"
    if (-not $json.EndsWith("`n")) { $json += "`n" }
    [IO.File]::WriteAllText((Join-Path $dir 'state.json'), $json, [Text.UTF8Encoding]::new($false))
}

function Get-StandardTwoPhasePlan {
    return @{
        summary = 'Test plan summary'
        phases  = @(
            @{
                n         = 1
                rationale = 'Phase one rationale'
                test      = 'pwsh -NoProfile -c "exit 0"'
                tasks     = @(
                    @{
                        id        = 't1'
                        title     = 'Task one'
                        dependsOn = @()
                        files     = @('src/a.ts')
                        test      = 'npm test'
                        profile   = 'code'
                        brief     = 'Do task one.'
                    },
                    @{
                        id        = 't2'
                        title     = 'Task two'
                        dependsOn = @('t1')
                        files     = @('src/b.ts')
                        test      = 'npm test'
                        profile   = 'code-hard'
                        brief     = 'Do task two.'
                    }
                )
            },
            @{
                n         = 2
                rationale = 'Phase two rationale'
                test      = 'pwsh -NoProfile -c "exit 0"'
                tasks     = @(
                    @{
                        id        = 't3'
                        title     = 'Task three'
                        dependsOn = @('t2')
                        files     = @('docs/readme.md')
                        test      = 'npm test'
                        profile   = 'code'
                        brief     = 'Do task three.'
                    }
                )
            }
        )
    }
}

function Move-FeatureToBuildStage {
    param(
        [string]$Repo,
        [string]$Name
    )
    Assert-FeatureOk (Invoke-FeatureInProcess @('gate', '-Gate', 'plan-approved', '-Quote', 'approve', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo)
    Assert-FeatureOk (Invoke-FeatureInProcess @('stage', '-To', 'build', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo)
}

function Import-TestPlan {
    param(
        [string]$Repo,
        [string]$Name,
        [hashtable]$Plan
    )
    New-FeatureAtStage -Repo $Repo -Name $Name -Stage 'plan'
    $planPath = Join-Path $TestDrive ("plan-$Name-{0}.json" -f [guid]::NewGuid())
    New-PlanFile -Path $planPath -Plan $Plan
    $r = Invoke-FeatureInProcess @('plan', '-PlanFile', $planPath, '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo
    Assert-FeatureOk $r
    return $r
}

function Write-FeatureJsonFileLocal {
    param([string]$Path, [object]$Feature)
    if ($Feature.gates -and $Feature.gates.PSObject.Properties) {
        foreach ($prop in $Feature.gates.PSObject.Properties) {
            $atP = $prop.Value.PSObject.Properties['at']
            if ($null -eq $atP) { continue }
            $atP.Value = ([datetime]$atP.Value).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        }
    }
    $json = $Feature | ConvertTo-Json -Depth 12
    $json = $json -replace '(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})\.\d+Z', '$1Z'
    $json = $json -replace "`r`n", "`n" -replace "`r", "`n"
    if (-not $json.EndsWith("`n")) { $json += "`n" }
    [IO.File]::WriteAllText($Path, $json, [Text.UTF8Encoding]::new($false))
}

function New-OneTaskPlan {
    param(
        [string]$TaskId = 't1',
        [string[]]$Files = @('src/a.ts'),
        [string]$Test = 'pwsh -NoProfile -c "exit 0"'
    )
    return @{
        summary = 'one task plan'
        phases  = @(
            @{
                n         = 1
                rationale = 'R'
                test      = 'pwsh -NoProfile -c "exit 0"'
                tasks     = @(
                    @{
                        id        = $TaskId
                        title     = 'Task'
                        dependsOn = @()
                        files     = $Files
                        test      = $Test
                        profile   = 'code'
                        brief     = 'Brief'
                    }
                )
            }
        )
    }
}

function New-TaskWorktree {
    param(
        [string]$Repo,
        [string]$Name,
        [string]$TaskId = 't1',
        [string[]]$Files = @('src/a.ts'),
        [string]$Test = 'pwsh -NoProfile -c "exit 0"',
        [switch]$NoRecord,
        [switch]$SkipPlanImport
    )
    if (-not $SkipPlanImport) {
        Import-TestPlan -Repo $Repo -Name $Name -Plan (New-OneTaskPlan -TaskId $TaskId -Files $Files -Test $Test) | Out-Null
    }
    $featJson = (& git -C $Repo show "HEAD:docs/features/$Name/feature.json") -join "`n" | ConvertFrom-Json
    $delegateId = $null
    foreach ($ph in @($featJson.phases)) {
        foreach ($t in @($ph.tasks)) {
            if ([string]$t.id -ceq $TaskId) {
                $delegateId = [string]$t.delegateTaskId
                break
            }
        }
    }
    if (-not $delegateId) { throw 'delegateTaskId not found' }
    $base = @(& git -C $Repo rev-parse "feature/$Name")[0]
    $driveRoot = [IO.Path]::GetFullPath(([string]$TestDrive).Trim())
    $wtRootPath = Join-Path $driveRoot ('wt-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $wtRootPath = [IO.Path]::GetFullPath($wtRootPath).Trim()
    if (-not $wtRootPath) { throw 'empty worktree path' }
    & git -C $Repo worktree add -b "xagent/$delegateId" $wtRootPath "feature/$Name" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'worktree add failed' }
    if (-not $NoRecord) {
        Assert-FeatureOk (Invoke-FeatureInProcess @(
                'task', '-Repo', $Repo, '-Name', $Name, '-Task', $TaskId,
                '-Worktree', $wtRootPath, '-BaseSha', $base
            ) -WorkingDirectory $Repo)
    }
    return [pscustomobject]@{
        Dir            = [string]$wtRootPath
        AgentBranch    = [string]"xagent/$delegateId"
        BaseSha        = [string]$base
        TaskId         = [string]$TaskId
        DelegateTaskId = [string]$delegateId
    }
}

function Get-TaskWorktreeRoot {
    param($Ctx)
    return ([string]$Ctx.Dir).Trim()
}

function Remove-TaskWorktree {
    param(
        [string]$Repo,
        [string]$WtRoot
    )
    & git -C $Repo worktree remove --force $WtRoot 2>&1 | Out-Null
    & git -C $Repo worktree prune 2>&1 | Out-Null
}

function New-FeatureBranchByHand {
    param(
        [string]$Repo,
        [string]$Name
    )
    & git -C $Repo switch -c "feature/$Name" main 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'branch create failed' }
    $featDir = Join-Path $Repo "docs/features/$Name"
    New-Item -ItemType Directory -Force $featDir | Out-Null
    $designDoc = "docs/designs/$Name.md"
    $feature = [ordered]@{
        name      = $Name
        stage     = 'design'
        checkin   = 'on-problems'
        designDoc = $designDoc
        gates     = @{}
    }
    $tplPath = Join-Path $PSScriptRoot '../templates/decisions.md'
    $tpl = [IO.File]::ReadAllText($tplPath, [Text.UTF8Encoding]::new($false))
    $tpl = $tpl -replace '<name>', $Name
    Write-FeatureJsonFileLocal (Join-Path $featDir 'feature.json') $feature
    $decPath = Join-Path $featDir 'decisions.md'
    $norm = $tpl -replace "`r`n", "`n" -replace "`r", "`n"
    if (-not $norm.EndsWith("`n")) { $norm += "`n" }
    [IO.File]::WriteAllText($decPath, $norm, [Text.UTF8Encoding]::new($false))
    & git -C $Repo add "docs/features/$Name" 2>&1 | Out-Null
    & git -C $Repo commit -m "feature($Name): start" 2>&1 | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'commit failed' }
    & git -C $Repo switch main 2>&1 | Out-Null
}

function Invoke-StatusOk {
    param(
        [string]$Repo,
        [string[]]$Extra = @()
    )
    $args = @('status', '-Repo', $Repo) + $Extra
    $r = Invoke-Feature $args -WorkingDirectory $Repo
    if ($r.ExitCode -ne 0 -or -not $r.Json -or -not $r.Json.ok) {
        throw "status failed: $($r.Raw)"
    }
    Test-Schema -Json $r.Raw -SchemaName 'status' | Should -BeTrue
    return $r.Json
}

function Invoke-ReconcileOk {
    param(
        [string]$Repo,
        [string]$Name
    )
    $r = Invoke-Feature @('reconcile', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo
    if ($r.ExitCode -ne 0 -or -not $r.Json -or -not $r.Json.ok) {
        throw "reconcile failed: $($r.Raw) $($r.Stderr)"
    }
    return $r.Json
}

function Get-PlanDelegateTaskId {
    param(
        [string]$Repo,
        [string]$Name,
        [string]$TaskId
    )
    $featJson = (& git -C $Repo show "HEAD:docs/features/$Name/feature.json") -join "`n" | ConvertFrom-Json
    foreach ($ph in @($featJson.phases)) {
        foreach ($t in @($ph.tasks)) {
            if ([string]$t.id -ceq $TaskId) { return [string]$t.delegateTaskId }
        }
    }
    throw 'delegateTaskId not found'
}

function Write-DelegateRunStdout {
    param(
        [string]$Repo,
        [string]$DelegateId,
        [string]$Stamp,
        [string]$Label = 'cursor',
        [string]$Content = '{}',
        [string]$RunSuffix = ''
    )
    $dir = Join-Path $Repo ".xagent/runs/${DelegateId}${RunSuffix}"
    New-Item -ItemType Directory -Force $dir | Out-Null
    $path = Join-Path $dir "$Stamp-$Label.stdout.json"
    [IO.File]::WriteAllText($path, $Content, [Text.UTF8Encoding]::new($false))
}

function Write-DelegateRunPid {
    param(
        [string]$Repo,
        [string]$DelegateId,
        [string]$Stamp,
        [string]$Label = 'cursor',
        [hashtable]$Body,
        [string]$RunSuffix = ''
    )
    $dir = Join-Path $Repo ".xagent/runs/${DelegateId}${RunSuffix}"
    New-Item -ItemType Directory -Force $dir | Out-Null
    $json = $Body | ConvertTo-Json -Compress
    [IO.File]::WriteAllText((Join-Path $dir "$Stamp-$Label.pid"), $json, [Text.UTF8Encoding]::new($false))
}

function New-OverlapTestPlan {
    param(
        [string]$FileA,
        [string]$FileB,
        [string]$IdA = 'ta',
        [string]$IdB = 'tb'
    )
    return @{
        summary = 'overlap test'
        phases  = @(
            @{
                n         = 1
                rationale = 'r'
                test      = 'pwsh -NoProfile -c "exit 0"'
                tasks     = @(
                    @{
                        id        = $IdA
                        title     = 'A'
                        dependsOn = @()
                        files     = @($FileA)
                        test      = 'pwsh -NoProfile -c "exit 0"'
                        profile   = 'code'
                        brief     = 'a'
                    },
                    @{
                        id        = $IdB
                        title     = 'B'
                        dependsOn = @()
                        files     = @($FileB)
                        test      = 'pwsh -NoProfile -c "exit 0"'
                        profile   = 'code'
                        brief     = 'b'
                    }
                )
            }
        )
    }
}

function New-ModelsFixture {
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$Json
    )
    if ([string]::IsNullOrWhiteSpace($Json)) {
        $Json = @'
{
  "version": 2,
  "agents": {
    "agy": { "enabled": true,
             "fiveHourFloorPercent": 5, "weeklyFloorPercent": 5 }
  },
  "roles": {
    "worker":      [ { "agent": "cursor", "model": "composer-2.5" } ],
    "worker-hard": [ { "agent": "cursor", "model": "grok-4.7-high" } ],
    "preflight":   [ { "agent": "cursor", "model": "composer-2.5" } ],
    "readiness":   [ { "agent": "cursor", "model": "deepseek-v41-flash-1017-medium" },
                     { "agent": "cursor", "model": "glm-5.2-high" } ],
    "judge-a":     [ { "agent": "cursor", "model": "grok-4.7-medium" },
                     { "agent": "cursor", "model": "glm-5.2-high" } ],
    "judge-b":     [ { "agent": "cursor", "model": "glm-5.2-high" },
                     { "agent": "cursor", "model": "grok-4.7-medium" } ],
    "judge-c":     [ { "agent": "agy",    "model": "gemini-4-neon-medium" },
                     { "agent": "cursor", "model": "glm-5.2-high" } ],
    "council-a":   [ { "agent": "cursor", "model": "grok-4.7-high" } ],
    "council-b":   [ { "agent": "cursor", "model": "glm-5.2-high" } ],
    "council-c":   [ { "agent": "agy",    "model": "gemini-4-neon-high" },
                     { "agent": "cursor", "model": "deepseek-v41-flash-1017-medium" } ],
    "drift":       [ { "agent": "cursor", "model": "grok-4.7-medium" },
                     { "agent": "cursor", "model": "glm-5.2-high" } ]
  },
  "profiles": {
    "code":      { "readOnly": false, "role": "worker" },
    "code-hard": { "readOnly": false, "role": "worker-hard" },
    "review":    { "readOnly": true },
    "council":   { "readOnly": true }
  },
  "lenses": {
    "comprehension": "preflight", "implementation_readiness": "readiness",
    "zoom_out": "judge-a", "structural": "judge-a", "codebase_details": "judge-c",
    "inventive_catalyst": "judge-b", "design_critic": "judge-c", "style": "judge-b",
    "drift_report": "drift"
  },
  "council": { "a": "council-a", "b": "council-b", "c": "council-c" },
  "blockedModelPatterns": [ "claude", "^auto$" ]
}
'@
    }
    $parent = Split-Path -Parent $Path
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    $text = $Json.Replace("`r`n", "`n").Replace("`r", "`n")
    if (-not $text.EndsWith("`n")) { $text += "`n" }
    [IO.File]::WriteAllText($Path, $text, [Text.UTF8Encoding]::new($false))
    $env:XAGENT_MODELS_PATH = [IO.Path]::GetFullPath($Path)
    $module = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../delegate/scripts/Roles.psm1'))
    Import-Module $module -Force -ErrorAction Stop -WarningAction SilentlyContinue
    return Read-ModelsConfig -Path $env:XAGENT_MODELS_PATH
}

function New-FakeAgyExe {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Source
    )
    $outDir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $outDir)) {
        New-Item -ItemType Directory -Force -Path $outDir | Out-Null
    }
    $ps51 = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $cmd = "Add-Type -TypeDefinition (Get-Content -Raw '$Source') -OutputAssembly '$Path' -OutputType ConsoleApplication"
    & $ps51 -NoProfile -Command $cmd
    if ($LASTEXITCODE -ne 0) { throw 'New-FakeAgyExe: compile failed' }
    if (-not (Test-Path -LiteralPath $Path)) { throw 'New-FakeAgyExe: exe missing' }
}

function New-AgyOAuthTokenFile {
    param(
        [Parameter(Mandatory)][string]$LoginFolder
    )
    $tokenPath = Join-Path $LoginFolder '.gemini\antigravity-cli\antigravity-oauth-token'
    $parent = Split-Path -Parent $tokenPath
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    [IO.File]::WriteAllText($tokenPath, 'fake-token', [Text.UTF8Encoding]::new($false))
    return $tokenPath
}
