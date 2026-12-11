#Requires -Modules @{ModuleName='Pester';ModuleVersion='5.5'}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-WorkGuard

    function script:Add-WorkGuardFeatureCommit {
        param(
            [Parameter(Mandatory)][string]$Repo,
            [Parameter(Mandatory)][string]$Name,
            [Parameter(Mandatory)][string]$Stage,
            [string]$Base,
            [string]$SignedOffSha
        )
        $dir = Join-Path $Repo "docs/features/$Name"
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $gates = [pscustomobject]@{}
        if (-not [string]::IsNullOrWhiteSpace($SignedOffSha)) {
            $gates = [pscustomobject]@{
                'signed-off' = [pscustomobject]@{
                    at    = '2026-01-01T00:00:00Z'
                    quote = "$Name signed off"
                    sha   = $SignedOffSha
                }
            }
        }
        $feature = [ordered]@{
            name      = $Name
            stage     = $Stage
            checkin   = 'on-problems'
            designDoc = "docs/designs/$Name.md"
            gates     = $gates
        }
        if ($PSBoundParameters.ContainsKey('Base')) {
            $feature.base = $Base
        }
        Write-FeatureJsonFileLocal -Path (Join-Path $dir 'feature.json') -Feature ([pscustomobject]$feature)
        Invoke-GitRepo $Repo 'add' '--' "docs/features/$Name/feature.json" | Out-Null
        Invoke-GitRepo $Repo 'commit' '-m' "feature(${Name}): $Stage" | Out-Null
    }

    function script:Get-WorkGuardListedFeature {
        param(
            [Parameter(Mandatory)][string]$Repository,
            [Parameter(Mandatory)][string]$Name
        )
        $rows = @(Get-FeatureList -Repository $Repository | Where-Object { $_.name -ceq $Name })
        if ($rows.Count -ne 1) { throw "expected one $Name row, found $($rows.Count)" }
        return $rows[0]
    }
}

Describe 'WorkGuard paths' {
    It 'is case-insensitive on a mixed-case path' {
        Test-PathInScope -Path 'Src/A.ts' -ScopeFiles @('src/a.ts') | Should -BeTrue
    }

    It 'matches a forward-slash path' {
        Test-PathInScope -Path 'docs/a/b.md' -ScopeFiles @('docs/') | Should -BeTrue
    }
}

Describe 'WorkGuard repository' {
    It 'Resolve-Repository -Repo returns that repo from another working directory' {
        $repo = New-TestRepo
        $outside = Join-Path $TestDrive 'wd-repo-arg'
        New-Item -ItemType Directory -Force -Path $outside | Out-Null
        $pushed = $false
        try {
            Push-Location -LiteralPath $outside
            $pushed = $true
            $got = Resolve-Repository -Repo $repo
        } finally {
            if ($pushed) { Pop-Location }
        }
        $full = ([IO.Path]::GetFullPath($repo)).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
        $top = & git -C $full 'rev-parse' '--show-toplevel' 2>$null
        $expected = $top.TrimEnd('/').Replace('/', [IO.Path]::DirectorySeparatorChar)
        $got | Should -Be $expected
    }

    It 'Resolve-Repository -Cwd returns the repo top when -Repo is empty outside that repo' {
        $repo = New-TestRepo
        $sub = Join-Path $repo 'nested'
        New-Item -ItemType Directory -Force -Path $sub | Out-Null
        $outside = Join-Path $TestDrive 'wd-cwd-arg'
        New-Item -ItemType Directory -Force -Path $outside | Out-Null
        $pushed = $false
        try {
            Push-Location -LiteralPath $outside
            $pushed = $true
            $got = Resolve-Repository -Repo '' -Cwd $sub
        } finally {
            if ($pushed) { Pop-Location }
        }
        $top = @(Invoke-GitRepo $sub 'rev-parse' '--show-toplevel')[0]
        $expected = $top.TrimEnd('/').Replace('/', [IO.Path]::DirectorySeparatorChar)
        $got | Should -Be $expected
        $got.TrimEnd('\', '/') | Should -Not -Be $sub.TrimEnd('\', '/')
    }

    It 'exports exactly the shared functions' {
        $expected = @(
            'Invoke-GitRepo'
            'Ensure-XagentExclude'
            'Test-TreeClean'
            'Get-FeatureBranchNames'
            'Get-FeatureJsonFromRef'
            'Get-FeatureBase'
            'Test-MergeBaseIsAncestor'
            'Test-CommitIsAncestor'
            'Get-EffectiveStage'
            'Get-FeatureList'
            'Get-InProgressFeatures'
            'Get-RecordedBaseBranches'
            'Get-UndeliveredBaseCommits'
            'Get-DocClaims'
            'Resolve-BaseBranch'
            'Resolve-MergeTarget'
            'Test-FeatureName'
            'Normalize-ScopePath'
            'Convert-ScopeGlobToRegex'
            'Test-PathInScope'
            'Test-MergeBlockingPorcelainLine'
            'Test-CachePath'
            'Limit-CommitMessage'
            'New-TaskTestWrapper'
            'Get-VerifySandboxProcessStartInfo'
            'Get-DelegateSandboxJsonFromStdout'
            'ConvertFrom-DelegateSandboxResult'
            'Resolve-Repository'
            'Enter-WorkLock'
            'Exit-WorkLock'
            'Get-OpenCycles'
            'Invoke-MergeNoFfOrAbort'
            'Test-CycleName'
            'New-TempWorktree'
            'Remove-TempWorktree'
            'Add-FilesToBranch'
            'Invoke-FeatureCommit'
        ) | Sort-Object
        $actual = @((Get-Module WorkGuard).ExportedFunctions.Keys) | Sort-Object
        ($actual -join "`n") | Should -Be ($expected -join "`n")
    }
}

Describe 'WorkGuard sandbox' {
    BeforeAll {
        $script:sandboxCommon = @{
            DelegateScript = 'C:\delegate\delegate.ps1'
            Repository     = 'C:\repo'
            WorktreePath   = 'C:\repo\wt'
            TestCommand    = 'Write-Output ok'
            TimeoutSec     = 30
        }
    }

    It 'puts -Feature immediately before the feature name' {
        $psi = Get-VerifySandboxProcessStartInfo @script:sandboxCommon -FeatureName 'demo'
        $list = @($psi.ArgumentList)
        $idx = [array]::IndexOf($list, '-Feature')
        $idx | Should -BeGreaterOrEqual 0
        $list[$idx + 1] | Should -Be 'demo'
    }

    It 'omits -Feature when the feature name is empty and keeps the other arguments' {
        $withName = @((Get-VerifySandboxProcessStartInfo @script:sandboxCommon -FeatureName 'demo').ArgumentList)
        $empty = @((Get-VerifySandboxProcessStartInfo @script:sandboxCommon -FeatureName '').ArgumentList)
        @($empty | Where-Object { $_ -eq '-Feature' }).Count | Should -Be 0
        foreach ($arg in $empty) {
            [string]::IsNullOrEmpty($arg) | Should -BeFalse
        }
        $idx = [array]::IndexOf($withName, '-Feature')
        $idx | Should -BeGreaterOrEqual 0
        $withName[$idx + 1] | Should -Be 'demo'
        $rest = [System.Collections.Generic.List[string]]::new()
        $rest.AddRange([string[]]$withName)
        $rest.RemoveAt($idx)
        $rest.RemoveAt($idx)
        ($rest -join "`n") | Should -Be ($empty -join "`n")
    }
}

Describe 'WorkGuard locks' {
    BeforeAll {
        $script:wgHeldLockPaths = [System.Collections.Generic.List[string]]::new()
    }

    AfterEach {
        foreach ($p in @($script:wgHeldLockPaths)) {
            try { Exit-WorkLock -Path $p } catch { }
        }
        $script:wgHeldLockPaths.Clear()
    }

    It 'refuses when lock matches this process pid and start time' {
        $lockPath = Join-Path $TestDrive 'wg-live.lock'
        $start = (Get-Process -Id $PID).StartTime.ToUniversalTime().ToString('o')
        $body = (@{ pid = $PID; startTime = $start } | ConvertTo-Json -Compress)
        New-Item -ItemType Directory -Force (Split-Path $lockPath -Parent) | Out-Null
        [IO.File]::WriteAllText($lockPath, $body, [Text.UTF8Encoding]::new($false))
        { Enter-WorkLock -Path $lockPath -Busy 'busy-msg' } | Should -Throw 'busy-msg'
    }

    It 'takes over a lock with a dead pid' {
        $lockPath = Join-Path $TestDrive 'wg-dead.lock'
        $dead = Start-Process -PassThru -WindowStyle Hidden -FilePath 'pwsh' -ArgumentList @('-NoProfile', '-Command', 'exit')
        $deadPid = $dead.Id
        $dead.WaitForExit()
        $body = (@{ pid = $deadPid; startTime = '2020-01-01T00:00:00.0000000Z' } | ConvertTo-Json -Compress)
        New-Item -ItemType Directory -Force (Split-Path $lockPath -Parent) | Out-Null
        [IO.File]::WriteAllText($lockPath, $body, [Text.UTF8Encoding]::new($false))
        Enter-WorkLock -Path $lockPath -Busy 'busy-msg'
        $script:wgHeldLockPaths.Add($lockPath) | Out-Null
        $obj = [IO.File]::ReadAllText($lockPath) | ConvertFrom-Json
        $obj.pid | Should -Be $PID
    }

    It 'takes over a lock with mismatched start time' {
        $lockPath = Join-Path $TestDrive 'wg-mismatch.lock'
        $body = (@{ pid = $PID; startTime = ((Get-Date).ToUniversalTime().AddHours(-1).ToString('o')) } | ConvertTo-Json -Compress)
        New-Item -ItemType Directory -Force (Split-Path $lockPath -Parent) | Out-Null
        [IO.File]::WriteAllText($lockPath, $body, [Text.UTF8Encoding]::new($false))
        Enter-WorkLock -Path $lockPath -Busy 'busy-msg'
        $script:wgHeldLockPaths.Add($lockPath) | Out-Null
        $obj = [IO.File]::ReadAllText($lockPath) | ConvertFrom-Json
        $obj.pid | Should -Be $PID
    }

    It 'takes over an unreadable lock file' {
        $lockPath = Join-Path $TestDrive 'wg-bad.lock'
        New-Item -ItemType Directory -Force (Split-Path $lockPath -Parent) | Out-Null
        [IO.File]::WriteAllText($lockPath, 'not json', [Text.UTF8Encoding]::new($false))
        Enter-WorkLock -Path $lockPath -Busy 'busy-msg'
        $script:wgHeldLockPaths.Add($lockPath) | Out-Null
        $obj = [IO.File]::ReadAllText($lockPath) | ConvertFrom-Json
        $obj.pid | Should -Be $PID
    }

    It 'holds two locks and releases them in reverse order' {
        $lockA = Join-Path $TestDrive 'wg-stack-a.lock'
        $lockB = Join-Path $TestDrive 'wg-stack-b.lock'
        Enter-WorkLock -Path $lockA -Busy 'busy-msg'
        Enter-WorkLock -Path $lockB -Busy 'busy-msg'
        $script:wgHeldLockPaths.Add($lockA) | Out-Null
        $script:wgHeldLockPaths.Add($lockB) | Out-Null
        Exit-WorkLock -Path $lockB
        $script:wgHeldLockPaths.Remove($lockB) | Out-Null
        Test-Path -LiteralPath $lockB | Should -BeFalse
        Test-Path -LiteralPath $lockA | Should -BeTrue
        Exit-WorkLock -Path $lockA
        $script:wgHeldLockPaths.Remove($lockA) | Out-Null
        Test-Path -LiteralPath $lockA | Should -BeFalse
    }

    It 'does not throw when exiting a path never entered' {
        $lockPath = Join-Path $TestDrive 'wg-never.lock'
        { Exit-WorkLock -Path $lockPath } | Should -Not -Throw
    }

    It 'creates nested parent folders when entering a deep lock path' {
        $lockPath = Join-Path $TestDrive 'nested/a/.lock'
        Enter-WorkLock -Path $lockPath -Busy 'busy-msg'
        $script:wgHeldLockPaths.Add($lockPath) | Out-Null
        Test-Path -LiteralPath $lockPath | Should -BeTrue
        Test-Path -LiteralPath ([IO.Path]::GetDirectoryName($lockPath)) | Should -BeTrue
    }

    It 'enter a then b, exit a then b, removes both lock files' {
        $lockA = Join-Path $TestDrive 'wg-ab-a/.lock'
        $lockB = Join-Path $TestDrive 'wg-ab-b/.lock'
        Enter-WorkLock -Path $lockA -Busy 'busy-msg'
        Enter-WorkLock -Path $lockB -Busy 'busy-msg'
        $script:wgHeldLockPaths.Add($lockA) | Out-Null
        $script:wgHeldLockPaths.Add($lockB) | Out-Null
        Exit-WorkLock -Path $lockA
        Exit-WorkLock -Path $lockB
        $script:wgHeldLockPaths.Clear()
        Test-Path -LiteralPath $lockA | Should -BeFalse
        Test-Path -LiteralPath $lockB | Should -BeFalse
    }

    It 'leaves an existing lock file when exiting a path not on the stack' {
        $lockPath = Join-Path $TestDrive 'wg-foreign.lock'
        $body = (@{ pid = 1; startTime = '2020-01-01T00:00:00.0000000Z' } | ConvertTo-Json -Compress)
        New-Item -ItemType Directory -Force (Split-Path $lockPath -Parent) | Out-Null
        [IO.File]::WriteAllText($lockPath, $body, [Text.UTF8Encoding]::new($false))
        Exit-WorkLock -Path $lockPath
        Test-Path -LiteralPath $lockPath | Should -BeTrue
    }
}

Describe 'WorkGuard open cycles' {
    It 'returns nothing when the light-cycle folder is absent' {
        $r = New-TestRepo
        @(Get-OpenCycles -Repository $r).Count | Should -Be 0
    }

    It 'excludes merged and stopped, includes open phases and unreadable fixtures' {
        $r = New-TestRepo
        $lc = Join-Path $r '.xagent' 'light-cycle'
        $fixtures = @{
            merged = '{"name":"m","phase":"merged","branch":"x/m"}'
            stopped = '{"name":"s","phase":"stopped","branch":"x/s"}'
            checklist = '{"name":"demo","phase":"checklist","branch":"fix/demo"}'
            executing = '{"phase":"executing","branch":null}'
            'not-json' = 'not json'
            'no-phase' = '{"name":"x"}'
            'bad-phase' = '{"phase":7}'
        }
        foreach ($entry in $fixtures.GetEnumerator()) {
            $dir = Join-Path $lc $entry.Key
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            [IO.File]::WriteAllText((Join-Path $dir 'cycle.json'), $entry.Value, [Text.UTF8Encoding]::new($false))
        }
        $skipDir = Join-Path $lc 'no-cycle-json'
        New-Item -ItemType Directory -Force -Path $skipDir | Out-Null

        $open = @(Get-OpenCycles -Repository $r)
        $open.Count | Should -Be 5

        $byName = @{}
        foreach ($item in $open) {
            $byName[$item.name] = $item
        }

        $byName['demo'].phase | Should -Be 'checklist'
        $byName['demo'].branch | Should -Be 'fix/demo'

        $byName['executing'].phase | Should -Be 'executing'
        $byName['executing'].branch | Should -Be $null

        foreach ($folder in @('not-json', 'no-phase', 'bad-phase')) {
            $byName[$folder].name | Should -Be $folder
            $byName[$folder].phase | Should -Be 'unreadable'
            $byName[$folder].branch | Should -Be $null
        }
    }
}

Describe 'WorkGuard merge' {
    It 'merges cleanly with trailer, two parents, and last message paragraph' {
        $r = New-TestRepo
        Invoke-GitRepo $r 'checkout' '-b' 'feat/demo' | Out-Null
        [IO.File]::WriteAllText((Join-Path $r 'feature.txt'), 'on branch', [Text.UTF8Encoding]::new($false))
        Invoke-GitRepo $r 'add' 'feature.txt' | Out-Null
        Invoke-GitRepo $r 'commit' '-m' 'branch work' | Out-Null
        Invoke-GitRepo $r 'checkout' 'main' | Out-Null

        $result = Invoke-MergeNoFfOrAbort -Repository $r -Branch 'feat/demo' -Message 'merge demo' -Trailer 'Xagent-Cycle: demo'
        $result.ok | Should -BeTrue
        $head = @(Invoke-GitRepo $r 'rev-parse' 'HEAD')[0]
        $result.mergeSha | Should -Be $head

        $parents = @(Invoke-GitRepo $r 'rev-list' '--parents' '-n' '1' 'HEAD')[0]
        ($parents -split '\s+').Count | Should -Be 3

        $body = (Invoke-GitRepo $r 'log' '-1' '--format=%B' | Out-String).Trim()
        $paragraphs = @($body -split "(\r?\n){2,}" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $paragraphs.Count | Should -BeGreaterOrEqual 2
        $paragraphs[-1].Trim() | Should -Be 'Xagent-Cycle: demo'
    }

    It 'uses a single message paragraph when trailer is empty' {
        $r = New-TestRepo
        Invoke-GitRepo $r 'checkout' '-b' 'side' | Out-Null
        [IO.File]::WriteAllText((Join-Path $r 'only.txt'), 'x', [Text.UTF8Encoding]::new($false))
        Invoke-GitRepo $r 'add' 'only.txt' | Out-Null
        Invoke-GitRepo $r 'commit' '-m' 'side' | Out-Null
        Invoke-GitRepo $r 'checkout' 'main' | Out-Null

        $result = Invoke-MergeNoFfOrAbort -Repository $r -Branch 'side' -Message 'one paragraph' -Trailer ''
        $result.ok | Should -BeTrue

        $body = (Invoke-GitRepo $r 'log' '-1' '--format=%B' | Out-String).Trim()
        ($body -split "(\r?\n){2,}").Count | Should -Be 1
        $body -match "`n\s*`n" | Should -BeFalse
    }

    It 'returns conflicts and leaves no MERGE_HEAD after abort' {
        $r = New-TestRepo
        $file = Join-Path $r 'conflict.txt'
        [IO.File]::WriteAllText($file, "line one`n", [Text.UTF8Encoding]::new($false))
        Invoke-GitRepo $r 'add' 'conflict.txt' | Out-Null
        Invoke-GitRepo $r 'commit' '-m' 'base' | Out-Null

        Invoke-GitRepo $r 'checkout' '-b' 'side' | Out-Null
        [IO.File]::WriteAllText($file, "line side`n", [Text.UTF8Encoding]::new($false))
        Invoke-GitRepo $r 'add' 'conflict.txt' | Out-Null
        Invoke-GitRepo $r 'commit' '-m' 'side' | Out-Null

        Invoke-GitRepo $r 'checkout' 'main' | Out-Null
        [IO.File]::WriteAllText($file, "line main`n", [Text.UTF8Encoding]::new($false))
        Invoke-GitRepo $r 'add' 'conflict.txt' | Out-Null
        Invoke-GitRepo $r 'commit' '-m' 'main' | Out-Null

        $result = Invoke-MergeNoFfOrAbort -Repository $r -Branch 'side' -Message 'merge side' -Trailer 'Xagent-Cycle: x'
        $result.ok | Should -BeFalse
        $result.conflicts | Should -Contain 'conflict.txt'

        & git -C $r rev-parse -q --verify MERGE_HEAD 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0

        @(Invoke-GitRepo $r 'status' '--porcelain').Count | Should -Be 0
    }
}

Describe 'WorkGuard cycle name' {
    It 'accepts 24 characters and refuses 25' {
        Test-CycleName ('a' * 24) | Should -BeTrue
        Test-CycleName ('a' * 25) | Should -BeFalse
    }

    It 'refuses leading dash, capitals, empty and null' {
        Test-CycleName '-x' | Should -BeFalse
        Test-CycleName 'Abc' | Should -BeFalse
        Test-CycleName '' | Should -BeFalse
        Test-CycleName $null | Should -BeFalse
    }
}

Describe 'WorkGuard base helpers' {
    It 'returns main when base is absent' {
        Get-FeatureBase -Feature ([pscustomobject]@{ name = 'queue' }) | Should -Be 'main'
    }

    It 'returns the base string when it matches the pattern' {
        Get-FeatureBase -Feature ([pscustomobject]@{ base = 'auto-reviewer' }) | Should -Be 'auto-reviewer'
    }

    It 'throws invalid base <Value>' -ForEach @(
        @{ Value = 'Auto/../x' }
        @{ Value = 'main' }
        @{ Value = 'feature/x' }
        @{ Value = 'AUTO.lock' }
        @{ Value = 42 }
    ) {
        $feature = [pscustomobject]@{ base = $Value }
        $thrown = $null
        try {
            Get-FeatureBase -Feature $feature
        } catch {
            $thrown = $_.Exception.Message
        }
        $thrown | Should -Be "invalid base $Value"
    }

    It 'keeps the schema base pattern' {
        $schemaPath = Join-Path $PSScriptRoot '../schemas/feature.schema.json'
        $schema = Get-Content -Raw -LiteralPath $schemaPath | ConvertFrom-Json
        $pattern = & (Get-Module WorkGuard) { $script:FeatureBasePattern }
        $pattern | Should -BeExactly $schema.properties.base.pattern
    }

    It 'is true when the ancestor commit is an ancestor of the descendant' {
        $repo = New-TestRepo
        & git -C $repo switch -c side 2>&1 | Out-Null
        [IO.File]::WriteAllText((Join-Path $repo 'side.txt'), "side`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add side.txt 2>&1 | Out-Null
        & git -C $repo commit -m 'side' 2>&1 | Out-Null
        Test-CommitIsAncestor -Repository $repo -Ancestor 'main' -Descendant 'side' | Should -BeTrue
    }

    It 'is false when the ancestor commit is not an ancestor of the descendant' {
        $repo = New-TestRepo
        & git -C $repo switch -c side 2>&1 | Out-Null
        [IO.File]::WriteAllText((Join-Path $repo 'side.txt'), "side`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add side.txt 2>&1 | Out-Null
        & git -C $repo commit -m 'side' 2>&1 | Out-Null
        Test-CommitIsAncestor -Repository $repo -Ancestor 'side' -Descendant 'main' | Should -BeFalse
    }

    It 'is true when both sides are the same commit' {
        $repo = New-TestRepo
        $sha = @(Invoke-GitRepo $repo 'rev-parse' 'HEAD')[0]
        Test-CommitIsAncestor -Repository $repo -Ancestor $sha -Descendant $sha | Should -BeTrue
    }

    It 'is false when the ancestor does not resolve' {
        $repo = New-TestRepo
        Test-CommitIsAncestor -Repository $repo -Ancestor 'no-such-ancestor' -Descendant 'main' | Should -BeFalse
    }

    It 'is false when the descendant does not resolve' {
        $repo = New-TestRepo
        Test-CommitIsAncestor -Repository $repo -Ancestor 'main' -Descendant 'no-such-descendant' | Should -BeFalse
    }

    It 'is false when neither side resolves' {
        $repo = New-TestRepo
        Test-CommitIsAncestor -Repository $repo -Ancestor 'no-such-ancestor' -Descendant 'no-such-descendant' | Should -BeFalse
    }
}

Describe 'WorkGuard resolver' {
    BeforeAll {
        function script:Set-BriefOnRef {
        param(
            [string]$Repo,
            [string]$Ref,
            [string]$BriefName,
            [string]$Body
        )
        & git -C $Repo switch $Ref 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "git switch $Ref failed" }
        $dir = Join-Path $Repo 'docs/briefs'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir "$BriefName.md"), $Body, [Text.UTF8Encoding]::new($false))
        & git -C $Repo add -- "docs/briefs/$BriefName.md" 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git add brief failed' }
        & git -C $Repo commit -m "brief $BriefName on $Ref" 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git commit brief failed' }
        }
    }

    It 'resolves main as default on main with no brief' {
        $repo = New-BaseBranchRepo
        $got = Resolve-BaseBranch -Repository $repo -Name 'novel'
        $got.base | Should -Be 'main'
        $got.baseFrom | Should -Be 'default'
    }

    It 'resolves the checked-out base branch when there is no brief' {
        $repo = New-BaseBranchRepo
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        $got = Resolve-BaseBranch -Repository $repo -Name 'novel'
        $got.base | Should -Be 'auto-reviewer'
        $got.baseFrom | Should -Be 'checkout'
    }

    It 'resolves the feature record base when checked out on the feature branch' {
        $repo = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch
        & git -C $repo switch feature/queue 2>&1 | Out-Null
        $got = Resolve-BaseBranch -Repository $repo -Name 'novel'
        $got.base | Should -Be 'auto-reviewer'
        $got.baseFrom | Should -Be 'feature'
    }

    It 'reads a brief vote from the brainstorm copy under .xagent' {
        $repo = New-BaseBranchRepo
        $dir = Join-Path $repo '.xagent/brainstorm/policy'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'concepts_brief.md'), "Base: auto-reviewer`n", [Text.UTF8Encoding]::new($false))
        $got = Resolve-BaseBranch -Repository $repo -Name 'policy'
        $got.base | Should -Be 'auto-reviewer'
        $got.baseFrom | Should -Be 'brief'
    }

    It 'reads a brief vote from the recorded base branch tree' {
        $repo = New-BaseBranchRepo -BriefOnly
        $got = Resolve-BaseBranch -Repository $repo -Name 'scoring'
        $got.base | Should -Be 'auto-reviewer'
        $got.baseFrom | Should -Be 'brief'
    }

    It 'reads a brief vote from the checkout branch tree' {
        $repo = New-BaseBranchRepo
        Set-BriefOnRef -Repo $repo -Ref 'auto-reviewer' -BriefName 'checkout-vote' -Body "Base: auto-reviewer`n"
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        $got = Resolve-BaseBranch -Repository $repo -Name 'checkout-vote'
        $got.base | Should -Be 'auto-reviewer'
        $got.baseFrom | Should -Be 'brief'
    }

    It 'reads a brief vote from main' {
        $repo = New-BaseBranchRepo
        Set-BriefOnRef -Repo $repo -Ref 'main' -BriefName 'main-only' -Body "Base: main`n"
        & git -C $repo switch main 2>&1 | Out-Null
        $got = Resolve-BaseBranch -Repository $repo -Name 'main-only'
        $got.base | Should -Be 'main'
        $got.baseFrom | Should -Be 'brief'
    }

    It 'ignores a brief copy without a Base line' {
        $repo = New-BaseBranchRepo
        Set-BriefOnRef -Repo $repo -Ref 'auto-reviewer' -BriefName 'silent' -Body "Status: draft`n"
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        $got = Resolve-BaseBranch -Repository $repo -Name 'silent'
        $got.base | Should -Be 'auto-reviewer'
        $got.baseFrom | Should -Be 'checkout'
    }

    It 'refuses two conflicting brief votes' {
        $repo = New-BaseBranchRepo -BriefOnly
        $dir = Join-Path $repo '.xagent/brainstorm/scoring'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'concepts_brief.md'), "Base: main`n", [Text.UTF8Encoding]::new($false))
        { Resolve-BaseBranch -Repository $repo -Name 'scoring' } | Should -Throw 'brief scoring says main on .xagent and auto-reviewer on auto-reviewer'
    }

    It 'refuses when a brief vote disagrees with the checkout base branch' {
        $repo = New-BaseBranchRepo
        $dir = Join-Path $repo '.xagent/brainstorm/split'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'concepts_brief.md'), "Base: main`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        { Resolve-BaseBranch -Repository $repo -Name 'split' } | Should -Throw 'brief says main, checkout says auto-reviewer; pass -Base'
    }

    It 'refuses when a brief vote disagrees with a checked-out feature base' {
        $repo = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch
        & git -C $repo switch feature/queue 2>&1 | Out-Null
        $dir = Join-Path $repo '.xagent/brainstorm/worker'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'concepts_brief.md'), "Base: main`n", [Text.UTF8Encoding]::new($false))
        { Resolve-BaseBranch -Repository $repo -Name 'worker' } | Should -Throw 'brief says main, checkout says auto-reviewer; pass -Base'
    }

    It 'lets -Base override every other signal' {
        $repo = New-BaseBranchRepo -BriefOnly
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        $got = Resolve-BaseBranch -Repository $repo -Name 'scoring' -Base 'auto-reviewer'
        $got.base | Should -Be 'auto-reviewer'
        $got.baseFrom | Should -Be 'flag'
    }

    It 'accepts -Base main' {
        $repo = New-BaseBranchRepo -BriefOnly
        $got = Resolve-BaseBranch -Repository $repo -Name 'scoring' -Base 'main'
        $got.base | Should -Be 'main'
        $got.baseFrom | Should -Be 'flag'
    }

    It 'falls back to main on a detached HEAD with no brief' {
        $repo = New-BaseBranchRepo
        $sha = @(& git -C $repo rev-parse 'main')[0]
        & git -C $repo checkout --detach $sha 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git checkout --detach failed' }
        $got = Resolve-BaseBranch -Repository $repo -Name 'novel'
        $got.base | Should -Be 'main'
        $got.baseFrom | Should -Be 'default'
    }

    It 'returns a feature merge target from the feature record' {
        $repo = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch
        Resolve-MergeTarget -Repository $repo -Name 'queue' | Should -Be 'auto-reviewer'
    }

    It 'returns main as merge target on main' {
        $repo = New-BaseBranchRepo
        Resolve-MergeTarget -Repository $repo | Should -Be 'main'
    }

    It 'returns a recorded base branch as merge target when checked out' {
        $repo = New-BaseBranchRepo -BriefOnly
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        Resolve-MergeTarget -Repository $repo | Should -Be 'auto-reviewer'
    }

    It 'refuses merge target on a feature branch' {
        $repo = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch
        & git -C $repo switch feature/queue 2>&1 | Out-Null
        { Resolve-MergeTarget -Repository $repo } | Should -Throw 'not on main or a base branch: feature/queue'
    }

    It 'refuses merge target on a detached HEAD' {
        $repo = New-BaseBranchRepo
        $sha = @(& git -C $repo rev-parse 'main')[0]
        & git -C $repo checkout --detach $sha 2>&1 | Out-Null
        { Resolve-MergeTarget -Repository $repo } | Should -Throw 'not on main or a base branch: HEAD'
    }

    It 'refuses merge target when the feature record is missing' {
        $repo = New-BaseBranchRepo
        { Resolve-MergeTarget -Repository $repo -Name 'missing' } | Should -Throw 'no feature record for missing'
    }
}

Describe 'WorkGuard base recorded' {
    It 'returns auto-reviewer from the brief on that branch' {
        $repo = New-BaseBranchRepo -BriefOnly
        $got = Get-RecordedBaseBranches -Repository $repo
        @($got) | Should -Be @('auto-reviewer')
    }

    It 'returns auto-reviewer from a Base line only on main while the branch exists' {
        $repo = New-TestRepo
        & git -C $repo branch auto-reviewer main 2>&1 | Out-Null
        $dir = Join-Path $repo 'docs/briefs'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'scoring.md'), "Base: auto-reviewer`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add docs/briefs/scoring.md 2>&1 | Out-Null
        & git -C $repo commit -m 'brief on main' 2>&1 | Out-Null
        $got = Get-RecordedBaseBranches -Repository $repo
        @($got) | Should -Be @('auto-reviewer')
    }

    It 'returns auto-reviewer from a finished feature whose branch was deleted' {
        $repo = New-BaseBranchRepo -FinishedFeature
        & git -C $repo show-ref --verify --quiet 'refs/heads/feature/queue' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        $got = Get-RecordedBaseBranches -Repository $repo
        @($got) | Should -Be @('auto-reviewer')
    }

    It 'returns auto-reviewer after the base is delivered' {
        $repo = New-BaseBranchRepo -FinishedFeature -Delivered
        $got = Get-RecordedBaseBranches -Repository $repo
        @($got) | Should -Be @('auto-reviewer')
    }

    It 'does not return a delivered base after the branch is deleted' {
        $repo = New-BaseBranchRepo -BriefOnly -Delivered
        $got = Get-RecordedBaseBranches -Repository $repo
        @($got) | Should -Be @('auto-reviewer')
        & git -C $repo branch -D auto-reviewer 2>&1 | Out-Null
        $LASTEXITCODE | Should -Be 0
        $got = Get-RecordedBaseBranches -Repository $repo
        @($got) | Should -Be @()
    }

    It 'a Base: main brief adds nothing' {
        $repo = New-TestRepo
        & git -C $repo branch other 2>&1 | Out-Null
        $dir = Join-Path $repo 'docs/briefs'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $body = "- Base: other`nBase:  other`nBase: main`nBase: other `n"
        [IO.File]::WriteAllText((Join-Path $dir 'scoring.md'), $body, [Text.UTF8Encoding]::new($false))
        & git -C $repo add docs/briefs/scoring.md 2>&1 | Out-Null
        & git -C $repo commit -m 'brief main' 2>&1 | Out-Null
        $got = Get-RecordedBaseBranches -Repository $repo
        @($got) | Should -Be @()
    }

    It 'a repo with no records returns an empty array' {
        $repo = New-TestRepo
        $got = Get-RecordedBaseBranches -Repository $repo
        $got -is [System.Array] | Should -BeTrue
        @($got).Count | Should -Be 0
    }

    It 'returns two bases in ordinal order' {
        $repo = New-TestRepo
        & git -C $repo branch alpha 2>&1 | Out-Null
        & git -C $repo branch zeta 2>&1 | Out-Null
        & git -C $repo switch -c feature/queue 2>&1 | Out-Null
        $featDir = Join-Path $repo 'docs/features/queue'
        New-Item -ItemType Directory -Force -Path $featDir | Out-Null
        [IO.File]::WriteAllText((Join-Path $featDir 'feature.json'), "{`"base`":`"zeta`"}`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add docs/features/queue/feature.json 2>&1 | Out-Null
        & git -C $repo commit -m 'tip base' 2>&1 | Out-Null
        & git -C $repo switch main 2>&1 | Out-Null
        $briefDir = Join-Path $repo 'docs/briefs'
        New-Item -ItemType Directory -Force -Path $briefDir | Out-Null
        [IO.File]::WriteAllText((Join-Path $briefDir 'alpha.md'), "Base: alpha`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add docs/briefs/alpha.md 2>&1 | Out-Null
        & git -C $repo commit -m 'brief alpha' 2>&1 | Out-Null
        $got = Get-RecordedBaseBranches -Repository $repo
        @($got) | Should -Be @('alpha', 'zeta')
    }

    It 'propagates invalid base from a feature tip' {
        $repo = New-TestRepo
        & git -C $repo switch -c feature/bad 2>&1 | Out-Null
        $dir = Join-Path $repo 'docs/features/bad'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'feature.json'), "{`"base`":`"main`"}`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add docs/features/bad/feature.json 2>&1 | Out-Null
        & git -C $repo commit -m 'bad base' 2>&1 | Out-Null
        $thrown = $null
        try { Get-RecordedBaseBranches -Repository $repo } catch { $thrown = $_.Exception.Message }
        $thrown | Should -Be 'invalid base main'
    }
}

Describe 'WorkGuard claims' {
    function script:Add-BaseDoc {
        param([string]$Repo, [string]$RelPath, [string]$Body)
        $full = Join-Path $Repo $RelPath.Replace('/', [IO.Path]::DirectorySeparatorChar)
        New-Item -ItemType Directory -Force (Split-Path $full) | Out-Null
        [IO.File]::WriteAllText($full, $Body, [Text.UTF8Encoding]::new($false))
        & git -C $Repo add -- $RelPath 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "git add $RelPath failed" }
        & git -C $Repo commit -m "add $RelPath" 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "git commit $RelPath failed" }
    }

    It 'lists unadopted top-level design and brief files on the base branch' {
        $repo = New-BaseBranchRepo
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        Add-BaseDoc $repo 'docs/designs/orphan.md' "# orphan`n"
        Add-BaseDoc $repo 'docs/briefs/orphan.md' "Name: orphan`n"
        & git -C $repo switch main 2>&1 | Out-Null
        @($(Get-DocClaims -Repository $repo -Base 'auto-reviewer')) | Should -Be @('docs/briefs/orphan.md', 'docs/designs/orphan.md')
    }

    It 'drops paths that exist on main' {
        $repo = New-TestRepo
        & git -C $repo branch auto-reviewer main 2>&1 | Out-Null
        Add-BaseDoc $repo 'docs/designs/shared.md' "main`n"
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        Add-BaseDoc $repo 'docs/designs/shared.md' "base`n"
        Add-BaseDoc $repo 'docs/designs/only-base.md' "base only`n"
        & git -C $repo switch main 2>&1 | Out-Null
        @($(Get-DocClaims -Repository $repo -Base 'auto-reviewer')) | Should -Be @('docs/designs/only-base.md')
    }

    It 'does not drop paths when main is missing' {
        $repo = New-TestRepo
        & git -C $repo branch auto-reviewer main 2>&1 | Out-Null
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        Add-BaseDoc $repo 'docs/designs/no-main-ref.md' "body`n"
        & git -C $repo branch -D main 2>&1 | Out-Null
        @($(Get-DocClaims -Repository $repo -Base 'auto-reviewer')) | Should -Be @('docs/designs/no-main-ref.md')
    }

    It 'claims a brief that has a Base line' {
        $repo = New-BaseBranchRepo -BriefOnly
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        Add-BaseDoc $repo 'docs/designs/unclaimed.md' "x`n"
        & git -C $repo switch main 2>&1 | Out-Null
        @($(Get-DocClaims -Repository $repo -Base 'auto-reviewer')) | Should -Be @('docs/designs/unclaimed.md')
    }

    It 'claims a design named in feature.json on the base branch' {
        $repo = New-BaseBranchRepo -FinishedFeature
        @($(Get-DocClaims -Repository $repo -Base 'auto-reviewer')) | Should -Be @()
    }

    It 'claims a design named in feature.json on a feature branch tip' {
        $repo = New-BaseBranchRepo
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        Add-BaseDoc $repo 'docs/designs/live.md' "# live`n"
        & git -C $repo switch -c feature/live 2>&1 | Out-Null
        $featDir = Join-Path $repo 'docs/features/live'
        New-Item -ItemType Directory -Force -Path $featDir | Out-Null
        $feature = [pscustomobject]@{
            name      = 'live'
            stage     = 'design'
            checkin   = 'on-problems'
            designDoc = 'docs/designs/live.md'
        }
        $featPath = Join-Path $featDir 'feature.json'
        Write-FeatureJsonFileLocal -Path $featPath -Feature $feature
        & git -C $repo add -- docs/features/live/feature.json 2>&1 | Out-Null
        & git -C $repo commit -m 'feature(live): start' 2>&1 | Out-Null
        & git -C $repo switch main 2>&1 | Out-Null
        @($(Get-DocClaims -Repository $repo -Base 'auto-reviewer')) | Should -Be @()
    }

    It 'claims a path named in a brief Source line on the base branch' {
        $repo = New-BaseBranchRepo
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        Add-BaseDoc $repo 'docs/designs/sourced.md' "design`n"
        Add-BaseDoc $repo 'docs/briefs/pointer.md' "Source: docs/designs/sourced.md`n"
        & git -C $repo switch main 2>&1 | Out-Null
        @($(Get-DocClaims -Repository $repo -Base 'auto-reviewer')) | Should -Be @('docs/briefs/pointer.md')
    }

    It 'ignores markdown in subfolders of docs/designs and docs/briefs' {
        $repo = New-BaseBranchRepo
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        Add-BaseDoc $repo 'docs/designs/sub/nested.md' "nested`n"
        Add-BaseDoc $repo 'docs/briefs/sub/nested.md' "nested`n"
        & git -C $repo switch main 2>&1 | Out-Null
        @($(Get-DocClaims -Repository $repo -Base 'auto-reviewer')) | Should -Be @()
    }

    It 'never lists review files under docs/features' {
        $repo = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch
        & git -C $repo switch auto-reviewer 2>&1 | Out-Null
        Add-BaseDoc $repo 'docs/features/queue/reviews/design-1.md' "review`n"
        & git -C $repo switch main 2>&1 | Out-Null
        @($(Get-DocClaims -Repository $repo -Base 'auto-reviewer')) | Should -Be @()
    }
}

Describe 'WorkGuard base fixture' {
    It 'leaves HEAD on main with a clean tree in every mode' {
        $modes = @(
            @{}
            @{ BriefOnly = $true }
            @{ FinishedFeature = $true }
            @{ FinishedFeature = $true; KeepFeatureBranch = $true }
            @{ Delivered = $true }
            @{ BriefOnly = $true; Delivered = $true }
            @{ FinishedFeature = $true; Delivered = $true }
            @{ HandMerged = $true }
            @{ HandMerged = $true; NoFf = $true }
            @{ NoFf = $true }
            @{ KeepFeatureBranch = $true }
        )
        foreach ($mode in $modes) {
            $repo = New-BaseBranchRepo @mode
            $head = @(& git -C $repo rev-parse --abbrev-ref HEAD)[0]
            $head | Should -Be 'main'
            $dirty = @(& git -C $repo status --porcelain)
            @($dirty | Where-Object { $_ }).Count | Should -Be 0
        }
    }

    It 'leaves auto-reviewer ahead of main by default' {
        $repo = New-BaseBranchRepo
        $main = @(Invoke-GitRepo $repo 'rev-parse' 'main')[0]
        $base = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        $main | Should -Not -Be $base
        Test-CommitIsAncestor -Repository $repo -Ancestor 'main' -Descendant 'auto-reviewer' | Should -BeTrue
        Test-CommitIsAncestor -Repository $repo -Ancestor 'auto-reviewer' -Descendant 'main' | Should -BeFalse
        @(Invoke-GitRepo $repo 'ls-tree' '--name-only' 'auto-reviewer' '--' 'docs/notes/base.md') | Should -Be @('docs/notes/base.md')
    }

    It 'commits the brief line on auto-reviewer and leaves it ahead of main' {
        $repo = New-BaseBranchRepo -BriefOnly
        $text = (Invoke-GitRepo $repo 'show' 'auto-reviewer:docs/briefs/scoring.md') -join "`n"
        $text.TrimEnd() | Should -Be 'Base: auto-reviewer'
        { Invoke-GitRepo $repo 'rev-parse' '--verify' '--quiet' 'auto-reviewer:docs/features/queue/feature.json' } | Should -Throw
        $main = @(Invoke-GitRepo $repo 'rev-parse' 'main')[0]
        $base = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        $main | Should -Not -Be $base
        Test-CommitIsAncestor -Repository $repo -Ancestor 'main' -Descendant 'auto-reviewer' | Should -BeTrue
    }

    It 'commits a schema-valid queue record whose signed-off sha is an ancestor' {
        $repo = New-BaseBranchRepo -FinishedFeature
        & git -C $repo show-ref --verify --quiet 'refs/heads/feature/queue' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        $json = (Invoke-GitRepo $repo 'show' 'auto-reviewer:docs/features/queue/feature.json') -join "`n"
        Test-Schema -Json $json -SchemaName 'feature' | Should -BeTrue
        $feat = $json | ConvertFrom-Json
        $feat.name | Should -Be 'queue'
        $feat.stage | Should -Be 'signoff'
        $feat.checkin | Should -Be 'on-problems'
        $feat.designDoc | Should -Be 'docs/designs/queue.md'
        $feat.base | Should -Be 'auto-reviewer'
        $sha = [string]$feat.gates.'signed-off'.sha
        $sha | Should -Match '^[0-9a-f]{40}$'
        Test-CommitIsAncestor -Repository $repo -Ancestor $sha -Descendant 'auto-reviewer' | Should -BeTrue
        @(Invoke-GitRepo $repo 'log' '-1' '--format=%s' 'auto-reviewer')[0] | Should -Be 'feature(queue): finish'
        $main = @(Invoke-GitRepo $repo 'rev-parse' 'main')[0]
        $base = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        $main | Should -Not -Be $base
        Test-CommitIsAncestor -Repository $repo -Ancestor 'main' -Descendant 'auto-reviewer' | Should -BeTrue
    }

    It 'keeps feature/queue only when -KeepFeatureBranch is set' {
        $kept = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch
        & git -C $kept show-ref --verify --quiet 'refs/heads/feature/queue' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Be 0
        $dropped = New-BaseBranchRepo -FinishedFeature
        & git -C $dropped show-ref --verify --quiet 'refs/heads/feature/queue' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        $ignored = New-BaseBranchRepo -KeepFeatureBranch
        & git -C $ignored show-ref --verify --quiet 'refs/heads/feature/queue' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
    }

    It 'records the delivery trailer on the merge commit' {
        $repo = New-BaseBranchRepo -Delivered
        $tip = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        $lines = @(Invoke-GitRepo $repo 'log' '-1' '--format=%(trailers:key=Xagent-Delivery,valueonly)')
        $trailer = (@($lines | Where-Object { $_ -is [string] -and -not [string]::IsNullOrWhiteSpace($_) }) -join "`n").Trim()
        $trailer | Should -Be "base=auto-reviewer sha=$tip"
        $parents = @(Invoke-GitRepo $repo 'rev-list' '--parents' '-n' '1' 'HEAD')[0]
        ($parents -split '\s+').Count | Should -Be 3
        Test-CommitIsAncestor -Repository $repo -Ancestor 'auto-reviewer' -Descendant 'main' | Should -BeTrue
    }

    It 'fast-forwards main onto auto-reviewer' {
        $repo = New-BaseBranchRepo -HandMerged
        $main = @(Invoke-GitRepo $repo 'rev-parse' 'main')[0]
        $base = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        $main | Should -Be $base
        & git -C $repo rev-parse --verify --quiet 'HEAD^2' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
    }

    It 'merges auto-reviewer with --no-ff when -HandMerged is set' {
        $repo = New-BaseBranchRepo -HandMerged -NoFf
        $main = @(Invoke-GitRepo $repo 'rev-parse' 'main')[0]
        $base = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        $main | Should -Not -Be $base
        Test-CommitIsAncestor -Repository $repo -Ancestor $base -Descendant 'main' | Should -BeTrue
        $parents = @(Invoke-GitRepo $repo 'rev-list' '--parents' '-n' '1' 'HEAD')[0]
        ($parents -split '\s+').Count | Should -Be 3
        $lines = @(Invoke-GitRepo $repo 'log' '-1' '--format=%(trailers:key=Xagent-Delivery,valueonly)')
        @($lines | Where-Object { $_ -is [string] -and -not [string]::IsNullOrWhiteSpace($_) }).Count | Should -Be 0
    }

    It 'ignores -NoFf unless -HandMerged is set' {
        $repo = New-BaseBranchRepo -NoFf
        $main = @(Invoke-GitRepo $repo 'rev-parse' 'main')[0]
        $base = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        $main | Should -Not -Be $base
        Test-CommitIsAncestor -Repository $repo -Ancestor 'main' -Descendant 'auto-reviewer' | Should -BeTrue
        & git -C $repo rev-parse --verify --quiet 'main^2' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
    }

    It 'throws when -Delivered and -HandMerged are both set' {
        { New-BaseBranchRepo -Delivered -HandMerged } | Should -Throw
    }
}

Describe 'WorkGuard base stage' {
    It 'stays abandoned when the base ref is gone' {
        $repo = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch
        Invoke-GitRepo $repo 'switch' 'feature/queue' | Out-Null
        $featPath = Join-Path $repo 'docs/features/queue/feature.json'
        $feat = Get-Content -Raw -LiteralPath $featPath | ConvertFrom-Json
        $feat.stage = 'abandoned'
        Write-FeatureJsonFileLocal -Path $featPath -Feature $feat
        Invoke-GitRepo $repo 'add' '--' 'docs/features/queue/feature.json' | Out-Null
        Invoke-GitRepo $repo 'commit' '-m' 'feature(queue): abandon' | Out-Null
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        Invoke-GitRepo $repo 'branch' '-D' 'auto-reviewer' | Out-Null
        $loaded = Get-FeatureJsonFromRef $repo 'feature/queue' 'queue'
        Get-EffectiveStage -Repository $repo -BranchName 'queue' -Feature $loaded | Should -Be 'abandoned'
        (Get-WorkGuardListedFeature -Repository $repo -Name 'queue').stage | Should -Be 'abandoned'
    }

    It 'returns done and lists the name when the feature ref is missing and it is signed off' {
        $onBase = New-BaseBranchRepo -FinishedFeature
        & git -C $onBase show-ref --verify --quiet 'refs/heads/feature/queue' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        & git -C $onBase show-ref --verify --quiet 'refs/heads/main' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Be 0
        $fromBase = Get-FeatureJsonFromRef $onBase 'auto-reviewer' 'queue'
        Get-EffectiveStage -Repository $onBase -BranchName 'queue' -Feature $fromBase | Should -Be 'done'
        $baseRow = Get-WorkGuardListedFeature -Repository $onBase -Name 'queue'
        $baseRow.stage | Should -Be 'done'
        $baseRow.base | Should -Be 'auto-reviewer'
        $baseRow.baseExists | Should -BeTrue
        $baseRow.shippedToMain | Should -BeFalse
        { Invoke-GitRepo $onBase 'rev-parse' '--verify' '--quiet' 'main:docs/features/queue/feature.json' } | Should -Throw

        $onMain = New-BaseBranchRepo -FinishedFeature -Delivered
        Invoke-GitRepo $onMain 'branch' '-D' 'auto-reviewer' | Out-Null
        & git -C $onMain show-ref --verify --quiet 'refs/heads/feature/queue' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        & git -C $onMain show-ref --verify --quiet 'refs/heads/auto-reviewer' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        $fromMain = Get-FeatureJsonFromRef $onMain 'main' 'queue'
        Get-EffectiveStage -Repository $onMain -BranchName 'queue' -Feature $fromMain | Should -Be 'done'
        $mainRow = Get-WorkGuardListedFeature -Repository $onMain -Name 'queue'
        $mainRow.stage | Should -Be 'done'
        $mainRow.base | Should -Be 'auto-reviewer'
        $mainRow.baseExists | Should -BeFalse
        $mainRow.shippedToMain | Should -BeTrue
    }

    It 'returns null and omits the name when the feature ref is missing and it is not signed off' {
        $repo = New-BaseBranchRepo
        Invoke-GitRepo $repo 'switch' 'auto-reviewer' | Out-Null
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'queue' -Stage 'build' -Base 'auto-reviewer'
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        & git -C $repo show-ref --verify --quiet 'refs/heads/feature/queue' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        $loaded = Get-FeatureJsonFromRef $repo 'auto-reviewer' 'queue'
        $stage = Get-EffectiveStage -Repository $repo -BranchName 'queue' -Feature $loaded
        $null -eq $stage | Should -BeTrue
        @(Get-FeatureList -Repository $repo | Where-Object { $_.name -ceq 'queue' }).Count | Should -Be 0
    }

    It 'returns the stored stage when a signed feature is not an ancestor of its base' {
        $repo = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch
        Invoke-GitRepo $repo 'switch' 'feature/queue' | Out-Null
        [IO.File]::WriteAllText((Join-Path $repo 'extra.txt'), "extra`n", [Text.UTF8Encoding]::new($false))
        Invoke-GitRepo $repo 'add' '--' 'extra.txt' | Out-Null
        Invoke-GitRepo $repo 'commit' '-m' 'feature(queue): extra' | Out-Null
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        $loaded = Get-FeatureJsonFromRef $repo 'feature/queue' 'queue'
        Get-EffectiveStage -Repository $repo -BranchName 'queue' -Feature $loaded | Should -Be 'signoff'
        (Get-WorkGuardListedFeature -Repository $repo -Name 'queue').stage | Should -Be 'signoff'
    }

    It 'returns the stored stage when the base is main and main is missing' {
        $repo = New-TestRepo
        $sha = @(Invoke-GitRepo $repo 'rev-parse' 'HEAD')[0]
        Invoke-GitRepo $repo 'switch' '-c' 'feature/queue' | Out-Null
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'queue' -Stage 'build' -SignedOffSha $sha
        Invoke-GitRepo $repo 'branch' '-D' 'main' | Out-Null
        & git -C $repo show-ref --verify --quiet 'refs/heads/main' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        $loaded = Get-FeatureJsonFromRef $repo 'feature/queue' 'queue'
        Get-EffectiveStage -Repository $repo -BranchName 'queue' -Feature $loaded | Should -Be 'build'
        $row = Get-WorkGuardListedFeature -Repository $repo -Name 'queue'
        $row.stage | Should -Be 'build'
        $row.base | Should -Be 'main'
        $row.baseExists | Should -BeFalse
    }
}

Describe 'WorkGuard base list' {
    It 'reports done with shippedToMain when the feature ref remains and the delivered base ref is gone' {
        $repo = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch -Delivered
        Invoke-GitRepo $repo 'branch' '-D' 'auto-reviewer' | Out-Null
        & git -C $repo show-ref --verify --quiet 'refs/heads/feature/queue' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Be 0
        $row = Get-WorkGuardListedFeature -Repository $repo -Name 'queue'
        $row.stage | Should -Be 'done'
        $row.baseExists | Should -BeFalse
        $row.shippedToMain | Should -BeTrue
    }

    It 'reports base-missing and leaves it out of in-progress when the signed feature is not on main' {
        $repo = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch
        Invoke-GitRepo $repo 'branch' '-D' 'auto-reviewer' | Out-Null
        $row = Get-WorkGuardListedFeature -Repository $repo -Name 'queue'
        $row.stage | Should -Be 'base-missing'
        $row.shippedToMain | Should -BeFalse
        $row.baseExists | Should -BeFalse
        @(Get-InProgressFeatures -Repository $repo | Where-Object { $_.name -ceq 'queue' }).Count | Should -Be 0
    }

    It 'keeps the stored stage in progress when the feature ref remains and the base ref is gone' {
        $repo = New-BaseBranchRepo
        Invoke-GitRepo $repo 'switch' '-c' 'feature/queue' 'auto-reviewer' | Out-Null
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'queue' -Stage 'build' -Base 'auto-reviewer'
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        Invoke-GitRepo $repo 'branch' '-D' 'auto-reviewer' | Out-Null
        $loaded = Get-FeatureJsonFromRef $repo 'feature/queue' 'queue'
        Get-EffectiveStage -Repository $repo -BranchName 'queue' -Feature $loaded | Should -Be 'build'
        $row = Get-WorkGuardListedFeature -Repository $repo -Name 'queue'
        $row.stage | Should -Be 'build'
        $row.baseExists | Should -BeFalse
        $row.shippedToMain | Should -BeFalse
        @(Get-InProgressFeatures -Repository $repo | ForEach-Object { $_.name }) | Should -Be @('queue')
    }

    It 'reports done on the base branch and shippedToMain only after delivery' {
        $repo = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch
        $row = Get-WorkGuardListedFeature -Repository $repo -Name 'queue'
        $row.stage | Should -Be 'done'
        $row.baseExists | Should -BeTrue
        $row.shippedToMain | Should -BeFalse

        $delivered = New-BaseBranchRepo -FinishedFeature -KeepFeatureBranch -Delivered
        $deliveredRow = Get-WorkGuardListedFeature -Repository $delivered -Name 'queue'
        $deliveredRow.stage | Should -Be 'done'
        $deliveredRow.baseExists | Should -BeTrue
        $deliveredRow.shippedToMain | Should -BeTrue
    }

    It 'lists records with no base under main with the same names and stages' {
        $repo = New-TestRepo
        $sha = @(Invoke-GitRepo $repo 'rev-parse' 'HEAD')[0]
        Invoke-GitRepo $repo 'switch' '-c' 'feature/open' | Out-Null
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'open' -Stage 'design'
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        Invoke-GitRepo $repo 'switch' '-c' 'feature/kept' | Out-Null
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'kept' -Stage 'signoff' -SignedOffSha $sha
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        $keptMerge = Invoke-MergeNoFfOrAbort -Repository $repo -Branch 'feature/kept' -Message 'feature(kept): finish'
        if (-not $keptMerge.ok) { throw $keptMerge.output }
        Invoke-GitRepo $repo 'switch' '-c' 'feature/gone' | Out-Null
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'gone' -Stage 'signoff' -SignedOffSha $sha
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        $goneMerge = Invoke-MergeNoFfOrAbort -Repository $repo -Branch 'feature/gone' -Message 'feature(gone): finish'
        if (-not $goneMerge.ok) { throw $goneMerge.output }
        Invoke-GitRepo $repo 'branch' '-D' 'feature/gone' | Out-Null

        $rows = @(Get-FeatureList -Repository $repo)
        @($rows | ForEach-Object { $_.name }) | Should -Be @('kept', 'open', 'gone')
        @($rows | ForEach-Object { $_.stage }) | Should -Be @('done', 'design', 'done')
        @($rows | ForEach-Object { $_.base }) | Should -Be @('main', 'main', 'main')
        @($rows | ForEach-Object { $_.baseExists }) | Should -Be @($true, $true, $true)
        @($rows | ForEach-Object { $_.shippedToMain }) | Should -Be @($true, $false, $true)
        @(Get-InProgressFeatures -Repository $repo | ForEach-Object { $_.name }) | Should -Be @('open')
    }

    It 'throws invalid base when a record base fails the pattern' {
        $repo = New-TestRepo
        Invoke-GitRepo $repo 'switch' '-c' 'feature/bad' | Out-Null
        $dir = Join-Path $repo 'docs/features/bad'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'feature.json'), "{`"stage`":`"design`",`"base`":`"main`"}`n", [Text.UTF8Encoding]::new($false))
        Invoke-GitRepo $repo 'add' '--' 'docs/features/bad/feature.json' | Out-Null
        Invoke-GitRepo $repo 'commit' '-m' 'bad base' | Out-Null
        $thrown = $null
        try { Get-FeatureList -Repository $repo } catch { $thrown = $_.Exception.Message }
        $thrown | Should -Be 'invalid base main'
    }

    It 'lists the tip once, then base-tree rows, then main rows without inherited records' {
        $repo = New-TestRepo
        $sha = @(Invoke-GitRepo $repo 'rev-parse' 'HEAD')[0]
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'plain' -Stage 'signoff' -SignedOffSha $sha
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'same' -Stage 'signoff' -Base 'auto-reviewer' -SignedOffSha $sha
        Invoke-GitRepo $repo 'branch' 'auto-reviewer' | Out-Null
        Invoke-GitRepo $repo 'switch' 'auto-reviewer' | Out-Null
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'mid' -Stage 'signoff' -Base 'auto-reviewer' -SignedOffSha $sha
        Invoke-GitRepo $repo 'switch' '-c' 'feature/same' | Out-Null
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'same' -Stage 'build' -Base 'auto-reviewer'
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'aaa' -Stage 'signoff' -SignedOffSha $sha

        $rows = @(Get-FeatureList -Repository $repo)
        @($rows | ForEach-Object { $_.name }) | Should -Be @('same', 'mid', 'aaa', 'plain')
        @($rows | ForEach-Object { $_.stage }) | Should -Be @('build', 'done', 'done', 'done')
        @($rows | ForEach-Object { $_.base }) | Should -Be @('auto-reviewer', 'auto-reviewer', 'main', 'main')
    }
}

Describe 'WorkGuard cat-file reader' {
    It 'reads feature.json through one cat-file batch and reports a missing path as null' {
        $repo = New-TestRepo
        $sha = @(Invoke-GitRepo $repo 'rev-parse' 'HEAD')[0]
        Add-WorkGuardFeatureCommit -Repo $repo -Name 'batch' -Stage 'signoff' -SignedOffSha $sha
        $first = Get-FeatureJsonFromRef $repo 'main' 'batch'
        $second = Get-FeatureJsonFromRef $repo 'main' 'batch'
        $first.name | Should -Be 'batch'
        $second.stage | Should -Be 'signoff'
        $second.gates.'signed-off'.sha | Should -Be $sha
        Get-FeatureJsonFromRef $repo 'main' 'missing' | Should -BeNullOrEmpty
    }
}

Describe 'WorkGuard temp worktrees' {
    BeforeAll {
        function script:Get-UnusedPid {
            $used = [System.Collections.Generic.HashSet[int]]::new()
            foreach ($p in Get-Process) { [void]$used.Add([int]$p.Id) }
            for ($n = 100000; $n -lt 2000000; $n += 13) {
                if (-not $used.Contains($n)) { return $n }
            }
            throw 'no unused pid'
        }

        function script:Get-SiblingRoot([string]$Repo) {
            $full = [IO.Path]::GetFullPath($Repo).TrimEnd('\', '/')
            $leaf = Split-Path $full -Leaf
            return (Join-Path (Split-Path $full -Parent) "$leaf.xagent")
        }

        function script:Clear-RepoWorktrees([string]$Repo) {
            $main = "$((& git -C $Repo rev-parse --show-toplevel) | Select-Object -First 1)".Trim()
            $lines = @(& git -C $Repo worktree list --porcelain 2>&1)
            $wt = $null
            $paths = [System.Collections.Generic.List[string]]::new()
            foreach ($line in $lines) {
                $text = "$line".TrimEnd("`r")
                if ($text.StartsWith('worktree ')) { $wt = $text.Substring(9).Trim() }
                elseif ([string]::IsNullOrWhiteSpace($text)) {
                    if ($wt) { $paths.Add($wt) }
                    $wt = $null
                }
            }
            if ($wt) { $paths.Add($wt) }
            $mainKey = [IO.Path]::GetFullPath($main).TrimEnd('\', '/').ToUpperInvariant()
            foreach ($p in $paths) {
                try {
                    $key = [IO.Path]::GetFullPath($p).TrimEnd('\', '/').ToUpperInvariant()
                    if ($key -eq $mainKey) { continue }
                } catch { }
                & git -C $Repo worktree remove --force -- $p 2>&1 | Out-Null
                if (Test-Path -LiteralPath $p) {
                    Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
            & git -C $Repo worktree prune 2>&1 | Out-Null
            $root = Get-SiblingRoot $Repo
            if (Test-Path -LiteralPath $root) {
                Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It 'creates a detached worktree named tmp-pid-guid under the sibling root' {
        $repo = New-TestRepo
        $sha = "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim()
        $created = $null
        try {
            $created = New-TempWorktree -Repository $repo -Commitish $sha
            $root = Get-SiblingRoot $repo
            $createdFull = [IO.Path]::GetFullPath($created).TrimEnd('\', '/')
            $rootFull = [IO.Path]::GetFullPath($root).TrimEnd('\', '/')
            $createdFull.StartsWith($rootFull + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) | Should -BeTrue
            $repoFull = [IO.Path]::GetFullPath($repo).TrimEnd('\', '/')
            $createdFull.StartsWith($repoFull + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) | Should -BeFalse
            (Split-Path $created -Leaf) | Should -Match "^tmp-$PID-[0-9a-f]{32}$"
            "$((& git -C $created rev-parse --abbrev-ref HEAD) | Select-Object -First 1)".Trim() | Should -Be 'HEAD'
            "$((& git -C $created rev-parse HEAD) | Select-Object -First 1)".Trim() | Should -Be $sha
            $listed = (& git -C $repo worktree list --porcelain | Out-String)
            $listed | Should -Match ([regex]::Escape((Split-Path $created -Leaf)))
        } finally {
            Clear-RepoWorktrees $repo
        }
    }

    It 'removes that worktree' {
        $repo = New-TestRepo
        $created = New-TempWorktree -Repository $repo -Commitish 'HEAD'
        $leaf = Split-Path $created -Leaf
        Remove-TempWorktree -Repository $repo -Path $created
        Test-Path -LiteralPath $created | Should -BeFalse
        $listed = (& git -C $repo worktree list --porcelain | Out-String)
        $listed | Should -Not -Match ([regex]::Escape($leaf))
        { Remove-TempWorktree -Repository $repo -Path $created } | Should -Not -Throw
        Clear-RepoWorktrees $repo
    }

    It 'sweeps dead pid folders and keeps a live one' {
        $repo = New-TestRepo
        $root = Get-SiblingRoot $repo
        New-Item -ItemType Directory -Force -Path $root | Out-Null
        $deadPid = Get-UnusedPid
        $deadPlainPid = Get-UnusedPid
        if ($deadPlainPid -eq $deadPid) { $deadPlainPid = Get-UnusedPid }
        $deadPath = Join-Path $root ("tmp-{0}-{1}" -f $deadPid, [guid]::NewGuid().ToString('N'))
        & git -C $repo worktree add --detach $deadPath HEAD 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'dead worktree add failed' }
        $plain = Join-Path $root ("tmp-{0}-{1}" -f $deadPlainPid, [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Force -Path $plain | Out-Null
        [IO.File]::WriteAllText((Join-Path $plain 'leftover.txt'), "x`n", [Text.UTF8Encoding]::new($false))
        $livePath = Join-Path $root ("tmp-{0}-{1}" -f $PID, [guid]::NewGuid().ToString('N'))
        & git -C $repo worktree add --detach $livePath HEAD 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'live worktree add failed' }
        $created = $null
        try {
            $created = New-TempWorktree -Repository $repo -Commitish 'HEAD'
            Test-Path -LiteralPath $deadPath | Should -BeFalse
            Test-Path -LiteralPath $plain | Should -BeFalse
            Test-Path -LiteralPath $livePath | Should -BeTrue
            Test-Path -LiteralPath $created | Should -BeTrue
            $listed = (& git -C $repo worktree list --porcelain | Out-String)
            $listed | Should -Not -Match ([regex]::Escape((Split-Path $deadPath -Leaf)))
            $listed | Should -Match ([regex]::Escape((Split-Path $livePath -Leaf)))
            $listed | Should -Match ([regex]::Escape((Split-Path $created -Leaf)))
        } finally {
            Clear-RepoWorktrees $repo
        }
    }
}

Describe 'WorkGuard add files' {
    BeforeAll {
        function script:New-Payload([string]$Text) {
            $path = Join-Path $TestDrive ("payload-{0}.txt" -f [guid]::NewGuid().ToString('N'))
            [IO.File]::WriteAllText($path, $Text, [Text.UTF8Encoding]::new($false))
            return $path
        }

        function script:Add-CallerDirt([string]$Repo) {
            [IO.File]::WriteAllText((Join-Path $Repo 'untracked-caller.txt'), "untracked-body`n", [Text.UTF8Encoding]::new($false))
            [IO.File]::WriteAllText((Join-Path $Repo 'staged-caller.txt'), "staged-body`n", [Text.UTF8Encoding]::new($false))
            & git -C $Repo add -- staged-caller.txt 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'git add staged-caller failed' }
        }

        function script:Get-CallerSnapshot([string]$Repo) {
            $status = (& git -C $Repo status --porcelain=v2 | Out-String).TrimEnd()
            $diff = (& git -C $Repo diff --binary | Out-String).TrimEnd()
            $cached = (& git -C $Repo diff --cached --binary | Out-String).TrimEnd()
            return "{0}`n---`n{1}`n---`n{2}" -f $status, $diff, $cached
        }

        function script:Get-ThrownMessage([scriptblock]$Action) {
            try {
                & $Action | Out-Null
                return $null
            } catch {
                return [string]$_.Exception.Message
            }
        }

        function script:Get-TempLeafNames([string]$Repo) {
            $full = [IO.Path]::GetFullPath($Repo).TrimEnd('\', '/')
            $root = Join-Path (Split-Path $full -Parent) ((Split-Path $full -Leaf) + '.xagent')
            if (-not (Test-Path -LiteralPath $root)) { return @() }
            return @((Get-ChildItem -LiteralPath $root -Directory -Filter 'tmp-*' -ErrorAction SilentlyContinue).Name)
        }
    }

    It 'commits on the current checkout and leaves unrelated dirt in place' {
        $repo = New-TestRepo
        & git -C $repo switch -c topic 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git switch topic failed' }
        Add-CallerDirt $repo
        $from = New-Payload "on-branch`n"
        $mainBefore = "$((& git -C $repo rev-parse main) | Select-Object -First 1)".Trim()
        $result = Add-FilesToBranch -Repository $repo -Branch 'topic' -Path 'docs/briefs/on.md' -From $from -Message 'add on'
        $result.branch | Should -Be 'topic'
        $result.checkout | Should -Be 'topic'
        $result.unchanged | Should -BeFalse
        $result.commit | Should -Match '^[0-9a-f]{40}$'
        $result.commit | Should -Be "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim()
        "$((& git -C $repo rev-parse --abbrev-ref HEAD) | Select-Object -First 1)".Trim() | Should -Be 'topic'
        "$((& git -C $repo rev-parse main) | Select-Object -First 1)".Trim() | Should -Be $mainBefore
        "$((& git -C $repo rev-parse 'HEAD:docs/briefs/on.md') | Select-Object -First 1)".Trim() | Should -Be "$((& git hash-object --no-filters -- $from) | Select-Object -First 1)".Trim()
        "$((& git -C $repo log -1 --format=%s) | Select-Object -First 1)".Trim() | Should -Be 'add on'
        $names = @(& git -C $repo show --name-only --pretty=format: HEAD)
        $names | Should -Contain 'docs/briefs/on.md'
        $names | Should -Not -Contain 'staged-caller.txt'
        @(& git -C $repo diff --cached --name-only) | Should -Contain 'staged-caller.txt'
        "$((& git -C $repo status --porcelain -- untracked-caller.txt) | Select-Object -First 1)" | Should -Match '^\?\?'
        @(Get-TempLeafNames $repo) | Should -BeNullOrEmpty
    }

    It 'refuses a modified or staged path on the current checkout' {
        $repo = New-TestRepo
        $dir = Join-Path $repo 'docs/briefs'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'a.md'), "committed`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add -- docs/briefs/a.md 2>&1 | Out-Null
        & git -C $repo commit -m 'add a' 2>&1 | Out-Null
        $tip = "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim()
        [IO.File]::WriteAllText((Join-Path $dir 'a.md'), "dirty`n", [Text.UTF8Encoding]::new($false))
        $from = New-Payload "replacement`n"
        $err = Get-ThrownMessage { Add-FilesToBranch -Repository $repo -Branch 'main' -Path 'docs/briefs/a.md' -From $from -Message 'replace' -Replace }
        $err | Should -Be 'docs/briefs/a.md has uncommitted changes'
        "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim() | Should -Be $tip
        [IO.File]::ReadAllText((Join-Path $dir 'a.md')) | Should -Be "dirty`n"

        & git -C $repo checkout -- docs/briefs/a.md 2>&1 | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'a.md'), "staged-edit`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add -- docs/briefs/a.md 2>&1 | Out-Null
        $err2 = Get-ThrownMessage { Add-FilesToBranch -Repository $repo -Branch 'main' -Path 'docs/briefs/a.md' -From $from -Message 'replace' -Replace }
        $err2 | Should -Be 'docs/briefs/a.md has uncommitted changes'
        "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim() | Should -Be $tip
        @(& git -C $repo diff --cached --name-only) | Should -Contain 'docs/briefs/a.md'
    }

    It 'refuses an untracked file at the path on the current checkout' {
        $repo = New-TestRepo
        $dir = Join-Path $repo 'docs/briefs'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'b.md'), "mine`n", [Text.UTF8Encoding]::new($false))
        $tip = "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim()
        $from = New-Payload "brief`n"
        $err = Get-ThrownMessage { Add-FilesToBranch -Repository $repo -Branch 'main' -Path 'docs/briefs/b.md' -From $from -Message 'add b' }
        $err | Should -Be 'docs/briefs/b.md has uncommitted changes'
        "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim() | Should -Be $tip
        [IO.File]::ReadAllText((Join-Path $dir 'b.md')) | Should -Be "mine`n"
    }

    It 'refuses when the branch is checked out in another worktree' {
        $repo = New-TestRepo
        & git -C $repo branch topic 2>&1 | Out-Null
        Add-CallerDirt $repo
        $before = Get-CallerSnapshot $repo
        $tip = "$((& git -C $repo rev-parse topic) | Select-Object -First 1)".Trim()
        $other = Join-Path $TestDrive ("wt-{0}" -f [guid]::NewGuid().ToString('N'))
        & git -C $repo worktree add $other topic 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'other worktree add failed' }
        try {
            $wanted = $null
            foreach ($line in @(& git -C $repo worktree list --porcelain)) {
                $text = "$line".TrimEnd("`r")
                if ($text.StartsWith('worktree ')) { $wanted = $text.Substring(9).Trim() }
                elseif ($text -eq 'branch refs/heads/topic') { break }
            }
            $from = New-Payload "nope`n"
            $err = Get-ThrownMessage { Add-FilesToBranch -Repository $repo -Branch 'topic' -Path 'docs/briefs/a.md' -From $from -Message 'add a' }
            $err | Should -Be "topic is checked out in another worktree: $wanted"
            "$((& git -C $repo rev-parse topic) | Select-Object -First 1)".Trim() | Should -Be $tip
            Get-CallerSnapshot $repo | Should -Be $before
            "$((& git -C $repo rev-parse --abbrev-ref HEAD) | Select-Object -First 1)".Trim() | Should -Be 'main'
        } finally {
            & git -C $repo worktree remove --force $other 2>&1 | Out-Null
            if (Test-Path -LiteralPath $other) { Remove-Item -LiteralPath $other -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It 'commits through a temporary worktree and leaves the caller byte-identical' {
        $repo = New-TestRepo
        & git -C $repo branch topic 2>&1 | Out-Null
        Add-CallerDirt $repo
        $before = Get-CallerSnapshot $repo
        $main = "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim()
        $old = "$((& git -C $repo rev-parse topic) | Select-Object -First 1)".Trim()
        $from = New-Payload "brief body`n"
        $result = Add-FilesToBranch -Repository $repo -Branch 'topic' -Path 'docs/briefs/hello.md' -From $from -Message 'add hello'
        $result.branch | Should -Be 'topic'
        $result.checkout | Should -Be 'main'
        $result.unchanged | Should -BeFalse
        $result.commit | Should -Match '^[0-9a-f]{40}$'
        $result.commit | Should -Be "$((& git -C $repo rev-parse topic) | Select-Object -First 1)".Trim()
        "$((& git -C $repo rev-parse 'topic^') | Select-Object -First 1)".Trim() | Should -Be $old
        "$((& git -C $repo rev-parse 'topic:docs/briefs/hello.md') | Select-Object -First 1)".Trim() | Should -Be "$((& git hash-object --no-filters -- $from) | Select-Object -First 1)".Trim()
        "$((& git -C $repo log -1 --format=%s topic) | Select-Object -First 1)".Trim() | Should -Be 'add hello'
        "$((& git -C $repo log -1 --format=%an topic) | Select-Object -First 1)".Trim() | Should -Be 'test'
        "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim() | Should -Be $main
        "$((& git -C $repo rev-parse --abbrev-ref HEAD) | Select-Object -First 1)".Trim() | Should -Be 'main'
        Test-Path -LiteralPath (Join-Path $repo 'docs/briefs/hello.md') | Should -BeFalse
        Get-CallerSnapshot $repo | Should -Be $before
        @(Get-TempLeafNames $repo) | Should -BeNullOrEmpty
    }

    It 'reports HEAD when the caller is detached' {
        $repo = New-TestRepo
        & git -C $repo branch topic 2>&1 | Out-Null
        & git -C $repo switch --detach 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'git switch --detach failed' }
        $head = "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim()
        $from = New-Payload "detached`n"
        $result = Add-FilesToBranch -Repository $repo -Branch 'topic' -Path 'docs/notes/d.md' -From $from -Message 'add detached'
        $result.checkout | Should -Be 'HEAD'
        $result.unchanged | Should -BeFalse
        "$((& git -C $repo rev-parse --abbrev-ref HEAD) | Select-Object -First 1)".Trim() | Should -Be 'HEAD'
        "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim() | Should -Be $head
        "$((& git -C $repo rev-parse topic) | Select-Object -First 1)".Trim() | Should -Be $result.commit
    }

    It 'retries a moved ref and refuses after 3' {
        $repo = New-TestRepo
        & git -C $repo branch topic 2>&1 | Out-Null
        Add-CallerDirt $repo
        $before = Get-CallerSnapshot $repo
        $from = New-Payload "moved`n"
        $state = @{ n = 0; repo = $repo; branch = 'topic' }
        $hook = {
            $state.n++
            $tree = "$((& git -C $state.repo rev-parse 'HEAD^{tree}') | Select-Object -First 1)".Trim()
            $created = "$((& git -C $state.repo commit-tree $tree -m "move $($state.n)") | Select-Object -First 1)".Trim()
            & git -C $state.repo update-ref "refs/heads/$($state.branch)" $created 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'hook update-ref failed' }
        }.GetNewClosure()
        $err = Get-ThrownMessage {
            Add-FilesToBranch -Repository $repo -Branch 'topic' -Path 'docs/briefs/m.md' -From $from -Message 'add m' -BeforeUpdateRef $hook
        }
        $err | Should -Be 'topic moved 3 times during the commit; try again'
        $state.n | Should -Be 3
        & git -C $repo cat-file -e 'topic:docs/briefs/m.md' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        Get-CallerSnapshot $repo | Should -Be $before
        @(Get-TempLeafNames $repo) | Should -BeNullOrEmpty

        $state2 = @{ n = 0; repo = $repo; branch = 'topic' }
        $hook2 = {
            $state2.n++
            if ($state2.n -ge 3) { return }
            $tree = "$((& git -C $state2.repo rev-parse 'HEAD^{tree}') | Select-Object -First 1)".Trim()
            $created = "$((& git -C $state2.repo commit-tree $tree -m "move $($state2.n)") | Select-Object -First 1)".Trim()
            & git -C $state2.repo update-ref "refs/heads/$($state2.branch)" $created 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'hook update-ref failed' }
        }.GetNewClosure()
        $result = Add-FilesToBranch -Repository $repo -Branch 'topic' -Path 'docs/briefs/m.md' -From $from -Message 'add m' -BeforeUpdateRef $hook2
        $state2.n | Should -Be 3
        $result.unchanged | Should -BeFalse
        $result.commit | Should -Be "$((& git -C $repo rev-parse topic) | Select-Object -First 1)".Trim()
        "$((& git -C $repo rev-parse 'topic:docs/briefs/m.md') | Select-Object -First 1)".Trim() | Should -Be "$((& git hash-object --no-filters -- $from) | Select-Object -First 1)".Trim()
        Get-CallerSnapshot $repo | Should -Be $before
        @(Get-TempLeafNames $repo) | Should -BeNullOrEmpty
    }

    It 'refuses an existing path without -Replace and no-ops identical bytes' {
        $repo = New-TestRepo
        & git -C $repo switch -c topic 2>&1 | Out-Null
        $dir = Join-Path $repo 'docs/briefs'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        [IO.File]::WriteAllText((Join-Path $dir 'a.md'), "same bytes`n", [Text.UTF8Encoding]::new($false))
        & git -C $repo add -- docs/briefs/a.md 2>&1 | Out-Null
        & git -C $repo commit -m 'add a' 2>&1 | Out-Null
        $tip = "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim()
        & git -C $repo switch main 2>&1 | Out-Null
        Add-CallerDirt $repo
        $before = Get-CallerSnapshot $repo
        $same = New-Payload "same bytes`n"
        $err = Get-ThrownMessage { Add-FilesToBranch -Repository $repo -Branch 'topic' -Path 'docs/briefs/a.md' -From $same -Message 'again' }
        $err | Should -Be 'docs/briefs/a.md already on topic'
        "$((& git -C $repo rev-parse topic) | Select-Object -First 1)".Trim() | Should -Be $tip
        Get-CallerSnapshot $repo | Should -Be $before

        $result = Add-FilesToBranch -Repository $repo -Branch 'topic' -Path 'docs/briefs/a.md' -From $same -Message 'again' -Replace
        $result.unchanged | Should -BeTrue
        $result.commit | Should -Be $tip
        $result.branch | Should -Be 'topic'
        $result.checkout | Should -Be 'main'
        "$((& git -C $repo rev-parse topic) | Select-Object -First 1)".Trim() | Should -Be $tip
        Get-CallerSnapshot $repo | Should -Be $before

        $changed = New-Payload "new bytes`n"
        $replaced = Add-FilesToBranch -Repository $repo -Branch 'topic' -Path 'docs/briefs/a.md' -From $changed -Message 'replace a' -Replace
        $replaced.unchanged | Should -BeFalse
        $replaced.commit | Should -Not -Be $tip
        "$((& git -C $repo rev-parse 'topic:docs/briefs/a.md') | Select-Object -First 1)".Trim() | Should -Be "$((& git hash-object --no-filters -- $changed) | Select-Object -First 1)".Trim()
        Get-CallerSnapshot $repo | Should -Be $before
    }

    It 'refuses a missing branch and invalid paths before any change' {
        $repo = New-TestRepo
        Add-CallerDirt $repo
        $before = Get-CallerSnapshot $repo
        $from = New-Payload "x`n"
        $tip = "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim()
        $missing = Get-ThrownMessage { Add-FilesToBranch -Repository $repo -Branch 'nope' -Path 'docs/a.md' -From $from -Message 'add' }
        $missing | Should -Be 'no branch nope'

        $bad = @(
            ''
            '.git'
            '.git/config'
            '.git/HEAD'
            'foo/../bar'
            '..'
            'foo/../../etc'
            'docs\a.md'
            'C:/Windows/note.md'
            'C:\Windows\note.md'
        )
        foreach ($p in $bad) {
            $err = Get-ThrownMessage { Add-FilesToBranch -Repository $repo -Branch 'main' -Path $p -From $from -Message 'add' }
            $err | Should -Be "invalid path: $p"
        }
        $kept = Get-ThrownMessage { Add-FilesToBranch -Repository $repo -Branch 'missing' -Path '.gitkeep' -From $from -Message 'add' }
        $kept | Should -Be 'no branch missing'
        $spaced = Get-ThrownMessage { Add-FilesToBranch -Repository $repo -Branch 'missing' -Path 'docs/my file.md' -From $from -Message 'add' }
        $spaced | Should -Be 'no branch missing'
        Get-CallerSnapshot $repo | Should -Be $before
        "$((& git -C $repo rev-parse HEAD) | Select-Object -First 1)".Trim() | Should -Be $tip
        @(Get-TempLeafNames $repo) | Should -BeNullOrEmpty
    }

    It 'runs the temporary worktree commit with hooks enabled' {
        $repo = New-TestRepo
        & git -C $repo branch topic 2>&1 | Out-Null
        $old = "$((& git -C $repo rev-parse topic) | Select-Object -First 1)".Trim()
        $hookDir = Join-Path $repo '.git/hooks'
        New-Item -ItemType Directory -Force -Path $hookDir | Out-Null
        [IO.File]::WriteAllText((Join-Path $hookDir 'pre-commit'), "#!/bin/sh`nexit 1`n", [Text.UTF8Encoding]::new($false))
        $from = New-Payload "hooked`n"
        $err = Get-ThrownMessage { Add-FilesToBranch -Repository $repo -Branch 'topic' -Path 'docs/briefs/h.md' -From $from -Message 'add h' }
        $err | Should -Not -BeNullOrEmpty
        "$((& git -C $repo rev-parse topic) | Select-Object -First 1)".Trim() | Should -Be $old
        @(Get-TempLeafNames $repo) | Should -BeNullOrEmpty
    }
}

Describe 'WorkGuard undelivered' {
    It 'flags a fast-forward of a base recorded by feature.json' {
        $repo = New-BaseBranchRepo -FinishedFeature -HandMerged
        $tip = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        $main = @(Invoke-GitRepo $repo 'rev-parse' 'main')[0]
        $main | Should -Be $tip
        $hit = Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer'
        $hit.base | Should -Be 'auto-reviewer'
        $hit.sha | Should -Be $tip
        $hit.sha | Should -Match '^[0-9a-f]{40}$'
    }

    It 'flags a --no-ff hand merge of a brief base' {
        $repo = New-BaseBranchRepo -BriefOnly -HandMerged -NoFf
        $tip = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        $main = @(Invoke-GitRepo $repo 'rev-parse' 'main')[0]
        $main | Should -Not -Be $tip
        $hit = Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer'
        $hit.base | Should -Be 'auto-reviewer'
        $hit.sha | Should -Be $tip
    }

    It 'does not flag a delivered base' {
        $brief = New-BaseBranchRepo -BriefOnly -Delivered
        Get-UndeliveredBaseCommits -Repository $brief -Base 'auto-reviewer' | Should -BeNullOrEmpty
        Invoke-GitRepo $brief 'commit' '--allow-empty' '-m' 'after delivery' | Out-Null
        Get-UndeliveredBaseCommits -Repository $brief -Base 'auto-reviewer' | Should -BeNullOrEmpty

        $feature = New-BaseBranchRepo -FinishedFeature -Delivered
        Get-UndeliveredBaseCommits -Repository $feature -Base 'auto-reviewer' | Should -BeNullOrEmpty
    }

    It 'does not flag main fast-forwarded into the base after a delivery' {
        $repo = New-BaseBranchRepo -FinishedFeature -Delivered
        Invoke-GitRepo $repo 'switch' 'auto-reviewer' | Out-Null
        Invoke-GitRepo $repo 'merge' '--ff-only' 'main' | Out-Null
        @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0] | Should -Be @(Invoke-GitRepo $repo 'rev-parse' 'main')[0]
        Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer' | Should -BeNullOrEmpty

        Invoke-GitRepo $repo 'commit' '--allow-empty' '-m' 'later own commit' | Out-Null
        $tip = @(Invoke-GitRepo $repo 'rev-parse' 'HEAD')[0]
        Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer' | Should -BeNullOrEmpty
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        Invoke-GitRepo $repo 'merge' '--ff-only' 'auto-reviewer' | Out-Null
        $hit = Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer'
        $hit.base | Should -Be 'auto-reviewer'
        $hit.sha | Should -Be $tip
    }

    It 'reports the newer tip when a delivery does not cover later own commits' {
        $repo = New-BaseBranchRepo -BriefOnly
        $deliveredSha = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        $first = Invoke-MergeNoFfOrAbort -Repository $repo -Branch $deliveredSha -Message 'deliver(auto-reviewer)' -Trailer "Xagent-Delivery: base=auto-reviewer sha=$deliveredSha"
        if (-not $first.ok) { throw $first.output }
        Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer' | Should -BeNullOrEmpty

        Invoke-GitRepo $repo 'switch' 'auto-reviewer' | Out-Null
        [IO.File]::WriteAllText((Join-Path $repo 'docs/briefs/scoring.md'), "Base: auto-reviewer`nlater`n", [Text.UTF8Encoding]::new($false))
        Invoke-GitRepo $repo 'add' '--' 'docs/briefs/scoring.md' | Out-Null
        Invoke-GitRepo $repo 'commit' '-m' 'later own commit' | Out-Null
        $tip = @(Invoke-GitRepo $repo 'rev-parse' 'HEAD')[0]
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        Invoke-GitRepo $repo 'merge' '--no-ff' '-m' 'merge auto-reviewer' 'auto-reviewer' | Out-Null
        $hit = Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer'
        $hit.base | Should -Be 'auto-reviewer'
        $hit.sha | Should -Be $tip
        $hit.sha | Should -Not -Be $deliveredSha
    }

    It 'reports the base tip when n is 0' {
        $ahead = New-BaseBranchRepo -BriefOnly
        $aheadTip = @(Invoke-GitRepo $ahead 'rev-parse' 'auto-reviewer')[0]
        Get-UndeliveredBaseCommits -Repository $ahead -Base 'auto-reviewer' | Should -BeNullOrEmpty
        $asTarget = Get-UndeliveredBaseCommits -Repository $ahead -Base 'auto-reviewer' -Target $aheadTip
        $asTarget.sha | Should -Be $aheadTip

        $repo = New-BaseBranchRepo -BriefOnly -HandMerged
        $tip = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        Invoke-GitRepo $repo 'commit' '--allow-empty' '-m' 'later on main' | Out-Null
        $main = @(Invoke-GitRepo $repo 'rev-parse' 'main')[0]
        $main | Should -Not -Be $tip
        $hit = Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer'
        $hit.sha | Should -Be $tip
    }

    It 'does not flag finish or cycle merges into main' {
        $repo = New-BaseBranchRepo -BriefOnly
        Invoke-GitRepo $repo 'switch' '-c' 'feature/queue' 'main' | Out-Null
        [IO.File]::WriteAllText((Join-Path $repo 'finish.txt'), "finish`n", [Text.UTF8Encoding]::new($false))
        Invoke-GitRepo $repo 'add' '--' 'finish.txt' | Out-Null
        Invoke-GitRepo $repo 'commit' '-m' 'feature(queue): work' | Out-Null
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        $finish = Invoke-MergeNoFfOrAbort -Repository $repo -Branch 'feature/queue' -Message 'feature(queue): finish'
        if (-not $finish.ok) { throw $finish.output }

        Invoke-GitRepo $repo 'switch' '-c' 'fix/typo' 'main' | Out-Null
        [IO.File]::WriteAllText((Join-Path $repo 'cycle.txt'), "cycle`n", [Text.UTF8Encoding]::new($false))
        Invoke-GitRepo $repo 'add' '--' 'cycle.txt' | Out-Null
        Invoke-GitRepo $repo 'commit' '-m' 'fix(typo): cycle' | Out-Null
        Invoke-GitRepo $repo 'switch' 'main' | Out-Null
        $cycle = Invoke-MergeNoFfOrAbort -Repository $repo -Branch 'fix/typo' -Message 'fix(typo): merge'
        if (-not $cycle.ok) { throw $cycle.output }

        Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer' | Should -BeNullOrEmpty
    }

    It 'does not check a base branch with no record' {
        $repo = New-BaseBranchRepo -HandMerged
        $tip = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        @(Invoke-GitRepo $repo 'rev-parse' 'main')[0] | Should -Be $tip
        Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer' | Should -BeNullOrEmpty
    }

    It 'counts an unresolvable delivery sha as not covered' {
        $repo = New-BaseBranchRepo -BriefOnly -Delivered
        $tip = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer' | Should -BeNullOrEmpty
        $bogus = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
        & git -C $repo rev-parse --verify --quiet "$bogus^{commit}" 2>&1 | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        Invoke-GitRepo $repo 'commit' '--allow-empty' '-m' 'bad delivery' '-m' "Xagent-Delivery: base=auto-reviewer sha=$bogus" | Out-Null
        $hit = Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer'
        $hit.base | Should -Be 'auto-reviewer'
        $hit.sha | Should -Be $tip
    }

    It 'matches only an exact base token' {
        $repo = New-BaseBranchRepo -BriefOnly
        $tip = @(Invoke-GitRepo $repo 'rev-parse' 'auto-reviewer')[0]
        $merged = Invoke-MergeNoFfOrAbort -Repository $repo -Branch 'auto-reviewer' -Message 'deliver(auto-reviewer)' -Trailer "Xagent-Delivery: base=auto-reviewer-extra sha=$tip"
        if (-not $merged.ok) { throw $merged.output }
        (Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer').sha | Should -Be $tip

        $repo2 = New-BaseBranchRepo -BriefOnly
        $tip2 = @(Invoke-GitRepo $repo2 'rev-parse' 'auto-reviewer')[0]
        $covered = Invoke-MergeNoFfOrAbort -Repository $repo2 -Branch 'auto-reviewer' -Message 'deliver(auto-reviewer)' -Trailer "Xagent-Delivery: sha=$tip2 base=auto-reviewer"
        if (-not $covered.ok) { throw $covered.output }
        Get-UndeliveredBaseCommits -Repository $repo2 -Base 'auto-reviewer' | Should -BeNullOrEmpty
    }

    It 'returns null when the base ref or the target does not resolve' {
        $repo = New-BaseBranchRepo -BriefOnly -HandMerged
        Get-UndeliveredBaseCommits -Repository $repo -Base 'missing' | Should -BeNullOrEmpty
        Get-UndeliveredBaseCommits -Repository $repo -Base 'auto-reviewer' -Target 'missing' | Should -BeNullOrEmpty
    }
}
