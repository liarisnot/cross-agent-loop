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
