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
