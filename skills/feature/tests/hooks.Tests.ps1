#Requires -Modules @{ModuleName='Pester';ModuleVersion='5.5'}

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestHelpers.ps1')
    Import-WorkGuard
    $script:SkillDir = ([IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))) -replace '\\', '/'
    $script:FeatureScript = Join-Path $PSScriptRoot '../scripts/feature.ps1'
    $script:HookTemplate = Join-Path $script:SkillDir 'hooks/pre-push'

    function script:Get-GitForWindowsSh {
        $git = Get-Command git -ErrorAction SilentlyContinue
        if (-not $git) { return $null }
        # git.exe may sit in cmd/, bin/, mingw64/bin/ or ucrt64/bin/: walk up to the install root.
        $dir = Split-Path -Parent $git.Source
        for ($level = 0; $level -lt 4 -and $dir; $level++) {
            foreach ($rel in @('bin/sh.exe', 'usr/bin/sh.exe')) {
                $candidate = Join-Path $dir ($rel -replace '/', [IO.Path]::DirectorySeparatorChar)
                if (Test-Path -LiteralPath $candidate) { return $candidate }
            }
            $dir = Split-Path -Parent $dir
        }
        return $null
    }

    function script:Get-InstalledPrePushHookPath {
        param([string]$Repo)
        $common = @(& git -C $Repo rev-parse --git-common-dir)[0]
        if (-not [IO.Path]::IsPathRooted($common)) { $common = Join-Path $Repo $common }
        return Join-Path $common 'hooks/pre-push'
    }

    function script:Install-TestPrePushHook {
        param(
            [string]$Repo,
            [string]$PwshPath,
            [string]$SkillDirPath
        )
        $hookFile = Get-InstalledPrePushHookPath $Repo
        $hookDir = Split-Path -Parent $hookFile
        if (-not (Test-Path -LiteralPath $hookDir)) {
            New-Item -ItemType Directory -Force -Path $hookDir | Out-Null
        }
        $pwsh = $PwshPath -replace '\\', '/'
        $skill = $SkillDirPath -replace '\\', '/'
        $text = [IO.File]::ReadAllText($script:HookTemplate)
        $text = $text.Replace('__PWSH__', $pwsh).Replace('__SKILL_DIR__', $skill)
        $text = $text -replace "`r`n", "`n" -replace "`r", "`n"
        if (-not $text.EndsWith("`n")) { $text += "`n" }
        [IO.File]::WriteAllText($hookFile, $text, [Text.UTF8Encoding]::new($false))
        return $hookFile
    }

    function script:Invoke-PrePushHook {
        param(
            [string]$Repo,
            [string]$HookPath,
            [string]$Stdin
        )
        $sh = Get-GitForWindowsSh
        if (-not $sh) { return $null }
        $psi = [System.Diagnostics.ProcessStartInfo]::new()
        $psi.FileName = $sh
        $hookForSh = $HookPath -replace '\\', '/'
        $psi.Arguments = $hookForSh
        $psi.WorkingDirectory = $Repo
        $psi.UseShellExecute = $false
        $psi.RedirectStandardInput = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.CreateNoWindow = $true
        $p = [System.Diagnostics.Process]::Start($psi)
        if ($null -ne $Stdin) {
            $p.StandardInput.Write($Stdin)
        }
        $p.StandardInput.Close()
        $stdout = $p.StandardOutput.ReadToEnd()
        $stderr = $p.StandardError.ReadToEnd()
        $p.WaitForExit()
        [pscustomobject]@{
            ExitCode = $p.ExitCode
            Stdout   = $stdout.TrimEnd()
            Stderr   = $stderr.TrimEnd()
        }
    }

    $script:GitSh = Get-GitForWindowsSh
    $script:GitShRunnable = $false
    if ($script:GitSh) {
        $probe = Start-Process -FilePath $script:GitSh -ArgumentList '-c', 'exit 0' -Wait -PassThru -NoNewWindow
        $script:GitShRunnable = ($probe.ExitCode -eq 0)
    }
}

Describe 'hooks' {
    BeforeEach {
        if (-not $script:GitSh) {
            Set-ItResult -Skipped -Because 'Git for Windows sh is not available'
        } elseif (-not $script:GitShRunnable) {
            Set-ItResult -Skipped -Because 'Git for Windows sh cannot start in this environment'
        }
    }

    It 'non-main push exits 0 and starts no pwsh' {
        $repo = New-BaseBranchRepo -Delivered
        $marker = Join-Path $TestDrive ("pwsh-marker-{0}" -f [guid]::NewGuid())
        $fakeDir = Join-Path $TestDrive ("fake-pwsh-{0}" -f [guid]::NewGuid())
        New-Item -ItemType Directory -Force -Path $fakeDir | Out-Null
        $fake = Join-Path $fakeDir 'pwsh.cmd'
        $markerSh = $marker -replace '\\', '/'
        Set-Content -LiteralPath $fake -Value "@echo off`r`necho ran>""$markerSh""" -NoNewline
        $hook = Install-TestPrePushHook -Repo $repo -PwshPath $fake -SkillDirPath $script:SkillDir
        $mainSha = "$(@(& git -C $repo rev-parse 'main')[0])".Trim()
        $stdin = "refs/heads/feature/x $mainSha refs/heads/feature/x $mainSha`n"
        $r = Invoke-PrePushHook -Repo $repo -HookPath $hook -Stdin $stdin
        $r.ExitCode | Should -Be 0
        $r.Stdout | Should -Be ''
        Test-Path -LiteralPath $marker | Should -BeFalse
    }

    It 'zero local sha exits 0' {
        $repo = New-BaseBranchRepo -HandMerged
        $hook = Install-TestPrePushHook -Repo $repo -PwshPath (Get-Process -Id $PID).Path -SkillDirPath $script:SkillDir
        $zero = '0000000000000000000000000000000000000000'
        $stdin = "refs/heads/main $zero refs/heads/main $zero`n"
        $r = Invoke-PrePushHook -Repo $repo -HookPath $hook -Stdin $stdin
        $r.ExitCode | Should -Be 0
    }

    It 'clean main push exits 0' {
        $repo = New-BaseBranchRepo -Delivered
        $hook = Install-TestPrePushHook -Repo $repo -PwshPath (Get-Process -Id $PID).Path -SkillDirPath $script:SkillDir
        $mainSha = "$(@(& git -C $repo rev-parse 'main')[0])".Trim()
        $stdin = "refs/heads/main $mainSha refs/heads/main $mainSha`n"
        $r = Invoke-PrePushHook -Repo $repo -HookPath $hook -Stdin $stdin
        $r.ExitCode | Should -Be 0
        $r.Stdout | Should -Be ''
    }

    It "undelivered push exits 3 and prints 'main contains BASE commits up to SHA that no delivery covers; run deliver, or reset main'" {
        $repo = New-BaseBranchRepo -BriefOnly -HandMerged
        $hook = Install-TestPrePushHook -Repo $repo -PwshPath (Get-Process -Id $PID).Path -SkillDirPath $script:SkillDir
        $tip = "$(@(& git -C $repo rev-parse 'auto-reviewer')[0])".Trim()
        $mainSha = "$(@(& git -C $repo rev-parse 'main')[0])".Trim()
        $stdin = "refs/heads/main $mainSha refs/heads/main $mainSha`n"
        $r = Invoke-PrePushHook -Repo $repo -HookPath $hook -Stdin $stdin
        $r.ExitCode | Should -Be 3
        $r.Stdout | Should -BeExactly "main contains auto-reviewer commits up to $tip that no delivery covers; run deliver, or reset main"
    }

    It "'git push origin BASE:main' is checked" {
        $repo = New-BaseBranchRepo -BriefOnly
        $hook = Install-TestPrePushHook -Repo $repo -PwshPath (Get-Process -Id $PID).Path -SkillDirPath $script:SkillDir
        $tip = "$(@(& git -C $repo rev-parse 'auto-reviewer')[0])".Trim()
        $zero = '0000000000000000000000000000000000000000'
        $stdin = "refs/heads/auto-reviewer $tip refs/heads/main $zero`n"
        $r = Invoke-PrePushHook -Repo $repo -HookPath $hook -Stdin $stdin
        $r.ExitCode | Should -Be 3
        $r.Stdout | Should -BeExactly "main contains auto-reviewer commits up to $tip that no delivery covers; run deliver, or reset main"
    }

    It 'missing script exits 0' {
        $repo = New-BaseBranchRepo -BriefOnly -HandMerged
        $emptySkill = Join-Path $TestDrive ("skill-missing-{0}" -f [guid]::NewGuid())
        New-Item -ItemType Directory -Force -Path (Join-Path $emptySkill 'hooks') | Out-Null
        Copy-Item -LiteralPath $script:HookTemplate -Destination (Join-Path $emptySkill 'hooks/pre-push')
        $hook = Install-TestPrePushHook -Repo $repo -PwshPath (Get-Process -Id $PID).Path -SkillDirPath $emptySkill
        $mainSha = "$(@(& git -C $repo rev-parse 'main')[0])".Trim()
        $stdin = "refs/heads/main $mainSha refs/heads/main $mainSha`n"
        $r = Invoke-PrePushHook -Repo $repo -HookPath $hook -Stdin $stdin
        $r.ExitCode | Should -Be 0
        $r.Stderr | Should -Match 'xagent pre-push: check-push exited'
    }
}