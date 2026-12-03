#Requires -Modules @{ModuleName='Pester';ModuleVersion='5.5'}

BeforeAll {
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

    $script:FixtureRoot = (Resolve-Path (Join-Path $PSScriptRoot 'fixtures/agy-usage')).Path
    $script:ModulePath = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/AgyUsage.psm1')).Path
    $script:FakeAgyCs = Join-Path $TestDrive 'FakeAgy.cs'
    $script:FakeAgyExe = Join-Path $TestDrive 'agy-root\agy.exe'
    @'
using System;
using System.IO;

public static class Program
{
    public static int Main(string[] args)
    {
        string profileOut = Environment.GetEnvironmentVariable("XAGENT_FAKE_AGY_USERPROFILE_OUT");
        string userProfile = Environment.GetEnvironmentVariable("USERPROFILE");
        if (!string.IsNullOrEmpty(profileOut) && !string.IsNullOrEmpty(userProfile))
        {
            File.WriteAllText(profileOut, userProfile);
        }

        string fail = Environment.GetEnvironmentVariable("XAGENT_FAKE_AGY_FAIL");
        if (!string.IsNullOrEmpty(fail))
        {
            return 1;
        }

        string failOnce = Environment.GetEnvironmentVariable("XAGENT_FAKE_AGY_FAIL_ONCE");
        string stateFile = Environment.GetEnvironmentVariable("XAGENT_FAKE_AGY_STATE");
        if (!string.IsNullOrEmpty(failOnce) && !string.IsNullOrEmpty(stateFile))
        {
            int n = 0;
            if (File.Exists(stateFile))
            {
                int.TryParse(File.ReadAllText(stateFile).Trim(), out n);
            }
            n = n + 1;
            File.WriteAllText(stateFile, n.ToString());
            if (n == 1)
            {
                return 1;
            }
        }

        string outputFile = Environment.GetEnvironmentVariable("XAGENT_FAKE_AGY_OUTPUT");
        if (!string.IsNullOrEmpty(outputFile) && File.Exists(outputFile))
        {
            string text = File.ReadAllText(outputFile);
            Console.Out.Write(text);
        }

        return 0;
    }
}
'@ | Set-Content -LiteralPath $script:FakeAgyCs -Encoding utf8
    New-FakeAgyExe -Path $script:FakeAgyExe -Source $script:FakeAgyCs

    $script:SavedEnv = @{}
    foreach ($name in @('XAGENT_AGY_ROOT', 'XAGENT_AGY_LOGIN', 'XAGENT_FAKE_AGY_OUTPUT', 'XAGENT_FAKE_AGY_FAIL', 'XAGENT_FAKE_AGY_FAIL_ONCE', 'XAGENT_FAKE_AGY_STATE', 'XAGENT_FAKE_AGY_USERPROFILE_OUT')) {
        $script:SavedEnv[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
    }

    Import-Module $script:ModulePath -Force
}

AfterAll {
    foreach ($name in @($script:SavedEnv.Keys)) {
        $old = $script:SavedEnv[$name]
        if ($null -eq $old) { Remove-Item "Env:$name" -ErrorAction SilentlyContinue }
        else { Set-Item -Path "Env:$name" -Value $old }
    }
    Remove-Module AgyUsage -ErrorAction SilentlyContinue
}

Describe 'Get-AgyExePath' {
    AfterEach {
        Remove-Item Env:XAGENT_AGY_ROOT -ErrorAction SilentlyContinue
    }

    It 'uses XAGENT_AGY_ROOT when set' {
        $root = Join-Path $TestDrive 'custom-agy'
        $env:XAGENT_AGY_ROOT = $root
        Get-AgyExePath | Should -Be (Join-Path $root 'agy.exe')
    }

    It 'defaults to LocalAppData agy bin' {
        $expected = Join-Path (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'agy\bin') 'agy.exe'
        Get-AgyExePath | Should -Be $expected
    }
}

Describe 'Get-AgyLoginFolder' {
    AfterEach {
        Remove-Item Env:XAGENT_AGY_LOGIN -ErrorAction SilentlyContinue
    }

    It 'uses XAGENT_AGY_LOGIN when set and trims separators' {
        $dir = Join-Path $TestDrive 'login-trail'
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $env:XAGENT_AGY_LOGIN = "$dir\"
        $full = [IO.Path]::GetFullPath($dir).TrimEnd([IO.Path]::DirectorySeparatorChar)
        Get-AgyLoginFolder | Should -Be $full
    }

    It 'defaults to LocalAppData xagent agy-login' {
        $expected = [IO.Path]::GetFullPath(
            (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'xagent\agy-login')
        ).TrimEnd([IO.Path]::DirectorySeparatorChar)
        Get-AgyLoginFolder | Should -Be $expected
    }
}

Describe 'ConvertFrom-AgyUsageText' {
    It 'parses the fixture' {
        $text = Get-Content -LiteralPath (Join-Path $script:FixtureRoot 'usage.txt') -Raw
        $u = ConvertFrom-AgyUsageText -Text $text
        $u.Keys | Should -Not -Contain 'error'
        $u.fiveHourPercent | Should -Be 99
        $u.weeklyPercent | Should -Be 99
        $u.fiveHourReset.UtcDateTime.ToString('o') | Should -Be '2026-12-04T01:22:19.0000000Z'
        $u.weeklyReset.UtcDateTime.ToString('o') | Should -Be '2026-12-09T20:25:30.0000000Z'
    }

    It 'returns error when a Gemini line is missing' {
        $text = "Gemini Models`tWeekly Limit Remaining`t99%`t2026-12-09T20:25:30Z"
        $u = ConvertFrom-AgyUsageText -Text $text
        $u.error | Should -Be 'missing Gemini Models usage line'
    }

    It 'rejects abc% as malformed' {
        $text = @(
            "Gemini Models`tWeekly Limit Remaining`tabc%`t2026-12-09T20:25:30Z"
            "Gemini Models`tFive Hour Limit Remaining`t99%`t2026-12-04T01:22:19Z"
        ) -join "`n"
        $u = ConvertFrom-AgyUsageText -Text $text
        $u.error | Should -Match 'malformed weekly percent'
    }

    It 'rejects percent above 100' {
        $text = @(
            "Gemini Models`tWeekly Limit Remaining`t101%`t2026-12-09T20:25:30Z"
            "Gemini Models`tFive Hour Limit Remaining`t99%`t2026-12-04T01:22:19Z"
        ) -join "`n"
        $u = ConvertFrom-AgyUsageText -Text $text
        $u.error | Should -Match 'malformed weekly percent'
    }

    It 'rejects a bad reset time' {
        $text = @(
            "Gemini Models`tWeekly Limit Remaining`t99%`tnot-a-time"
            "Gemini Models`tFive Hour Limit Remaining`t99%`t2026-12-04T01:22:19Z"
        ) -join "`n"
        $u = ConvertFrom-AgyUsageText -Text $text
        $u.error | Should -Match 'malformed weekly reset'
    }
}

Describe 'ConvertFrom-AgyModelsText' {
    It 'parses the fixture' {
        $text = Get-Content -LiteralPath (Join-Path $script:FixtureRoot 'models.txt') -Raw
        $ids = ConvertFrom-AgyModelsText -Text $text
        $ids | Should -Be @('gemini-4-neon-high', 'gemini-4-neon-medium', 'claude-opus-5-5-high')
    }
}

Describe 'Test-AgyQuotaFloor' {
    It 'returns null when above both floors' {
        $usage = [ordered]@{ fiveHourPercent = 50; weeklyPercent = 50 }
        Test-AgyQuotaFloor -Usage $usage -FiveHourFloor 5 -WeeklyFloor 5 | Should -BeNullOrEmpty
    }

    It 'refuses at the five-hour floor' {
        $usage = [ordered]@{ fiveHourPercent = 5; weeklyPercent = 50 }
        Test-AgyQuotaFloor -Usage $usage -FiveHourFloor 5 -WeeklyFloor 5 | Should -Be 'quota: five-hour 5%'
    }

    It 'refuses below the five-hour floor' {
        $usage = [ordered]@{ fiveHourPercent = 4; weeklyPercent = 50 }
        Test-AgyQuotaFloor -Usage $usage -FiveHourFloor 5 -WeeklyFloor 5 | Should -Be 'quota: five-hour 4%'
    }

    It 'refuses at the weekly floor when five-hour is clear' {
        $usage = [ordered]@{ fiveHourPercent = 50; weeklyPercent = 5 }
        Test-AgyQuotaFloor -Usage $usage -FiveHourFloor 5 -WeeklyFloor 5 | Should -Be 'quota: weekly 5%'
    }

    It 'returns unknown for usage error' {
        $usage = [ordered]@{ error = 'parse failed' }
        Test-AgyQuotaFloor -Usage $usage -FiveHourFloor 5 -WeeklyFloor 5 | Should -Be 'quota: unknown (parse failed)'
    }
}

Describe 'Get-AgyUsage and Get-AgyModels with fake agy' {
    BeforeEach {
        $env:XAGENT_AGY_ROOT = Split-Path -Parent $script:FakeAgyExe
        Remove-Item Env:XAGENT_FAKE_AGY_FAIL -ErrorAction SilentlyContinue
        Remove-Item Env:XAGENT_FAKE_AGY_FAIL_ONCE -ErrorAction SilentlyContinue
        Remove-Item Env:XAGENT_FAKE_AGY_STATE -ErrorAction SilentlyContinue
    }

    It 'runs usage against the fixture and passes login identity' {
        $login = Join-Path $TestDrive 'login-a'
        New-Item -ItemType Directory -Force -Path $login | Out-Null
        $profileLog = Join-Path $TestDrive 'profile-seen.txt'
        if (Test-Path -LiteralPath $profileLog) { Remove-Item -LiteralPath $profileLog -Force }
        $env:XAGENT_FAKE_AGY_OUTPUT = Join-Path $script:FixtureRoot 'usage.txt'
        $env:XAGENT_FAKE_AGY_USERPROFILE_OUT = $profileLog
        $u = Get-AgyUsage -LoginFolder $login -RetryDelaySec 0
        $u.fiveHourPercent | Should -Be 99
        [IO.File]::ReadAllText($profileLog).Trim() | Should -Be ([IO.Path]::GetFullPath($login).TrimEnd('\'))
    }

    It 'retries once after failure then returns error' {
        $login = Join-Path $TestDrive 'login-b'
        New-Item -ItemType Directory -Force -Path $login | Out-Null
        $env:XAGENT_FAKE_AGY_FAIL = '1'
        $u = Get-AgyUsage -LoginFolder $login -RetryDelaySec 0
        $u.error | Should -Not -BeNullOrEmpty
    }

    It 'succeeds on second attempt after fail-once' {
        $login = Join-Path $TestDrive 'login-c'
        New-Item -ItemType Directory -Force -Path $login | Out-Null
        $state = Join-Path $TestDrive 'agy-state.txt'
        if (Test-Path -LiteralPath $state) { Remove-Item -LiteralPath $state -Force }
        $env:XAGENT_FAKE_AGY_FAIL_ONCE = '1'
        $env:XAGENT_FAKE_AGY_STATE = $state
        $env:XAGENT_FAKE_AGY_OUTPUT = Join-Path $script:FixtureRoot 'usage.txt'
        $u = Get-AgyUsage -LoginFolder $login -RetryDelaySec 0
        $u.weeklyPercent | Should -Be 99
    }

    It 'runs models against the fixture' {
        $login = Join-Path $TestDrive 'login-d'
        New-Item -ItemType Directory -Force -Path $login | Out-Null
        $env:XAGENT_FAKE_AGY_OUTPUT = Join-Path $script:FixtureRoot 'models.txt'
        $ids = Get-AgyModels -LoginFolder $login
        $ids | Should -Be @('gemini-4-neon-high', 'gemini-4-neon-medium', 'claude-opus-5-5-high')
    }
}