#Requires -Modules @{ModuleName='Pester';ModuleVersion='5.5'}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-WorkGuard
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
