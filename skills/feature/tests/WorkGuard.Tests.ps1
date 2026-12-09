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
            'Test-MergeBaseIsAncestor'
            'Get-EffectiveStage'
            'Get-FeatureList'
            'Get-InProgressFeatures'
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
