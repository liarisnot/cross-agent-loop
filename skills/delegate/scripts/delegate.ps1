<#
.SYNOPSIS
  Delegate one subtask to a Cursor CLI worker or read-only reviewer, run headlessly
  in an isolated git worktree. Prints one compact JSON summary.

.DESCRIPTION
  Guardrails (why this script is allow-listed instead of the raw CLI):
    - The worker ALWAYS runs in a dedicated git worktree on branch xagent/<TaskId>,
      never in the main checkout. Read-only runs (review, council) get a detached,
      throwaway worktree <TaskId>-<Seat|Agent>.
    - Hard timeout; the whole process tree is killed when it expires.
    - Known secret variables are removed from the worker's environment (best effort).
    - Read-only runs have project rule files (AGENTS.md, CLAUDE.md, .cursor/ ...) removed
      from their worktree, unless -KeepRuleFiles; they are restored before the read-only check.
    - Every prompt, stdout and stderr is logged to <repo>\.xagent\runs\<TaskId>\.
    - The worker is told not to commit or push; the lead reviews and merges.
    - agy read-only runs call agy.exe with the documented flags only, and run in the same Windows AppContainer as Cursor; only the executable and its flags differ (the manual -Agent agy -Model debug path needs -NoSandbox).
    - Cursor workers, review lenses and council seats run in a Windows AppContainer by default.
      A run can reach its worktree (read-only runs can only read it), its run home, and that repo's
      git data. Everything else on disk is denied. Drive letters and the optional read list live in
      sandbox.json under $env:XAGENT_SANDBOX_ROOT, or %LOCALAPPDATA%\xagent when that variable is unset.
    - -NoSandbox runs the agent (Cursor or agy) as the user account, outside the AppContainer.
    - -SandboxCheck [-Repo <repo>] [-Reserve a,b,c | -Release] checks the sandbox, reserves three
      drive letters (the first is the runtime letter), or releases them. It prints one JSON object
      and does not start a worker.
    - -SandboxEnv [-Apply] [-Rebuild <project>] reports or builds the repo's sandbox Python environments at -Base.
    - -SandboxRun -Command <cmd> runs one plain command in the sandbox with the repo's environments (no Cursor worker).
    - -AgyLogin [-TimeoutSec <seconds>] signs agy in. It prints one JSON line, and a waiting line once the link is ready. It does not take -Repo.
    - -AgyLogout deletes the agy login folder and prints one JSON line. It does not take -Repo.

  Layout:
    <repo>\.xagent\runs\<TaskId>\<stamp>-<Seat|Agent>.{prompt.txt,stdout.json,stderr.txt,pid}
    <repoParent>\<repoName>.xagent\<TaskId>[-<Seat|Agent>]\   (worktree)
    <worktree>\.xagent\task-<stamp>.md, result.json, base.sha  (hand-off files)
    $env:XAGENT_LOG_DIR (default %LOCALAPPDATA%\xagent)\runs.jsonl   (one line per run)
  .xagent/ is added to the repo's .git/info/exclude (not to .gitignore).

.PARAMETER Mode
  review (default) or brainstorm; brainstorm needs -Profile review and sends a feature concept instead of a document, with no standard.

.EXAMPLE
  pwsh -NoProfile -File delegate.ps1 -Agent cursor -Repo D:\proj -TaskId add-mul -TaskFile D:\proj\.xagent\tasks\add-mul.md
  pwsh -NoProfile -File delegate.ps1 -Agent cursor -Repo D:\proj -TaskId add-mul -TaskFile review1.md -Resume <session_id>
  pwsh -NoProfile -File delegate.ps1 -Profile review -Persona zoom_out -Repo D:\proj -TaskId r1-zo -TaskFile t.md
  pwsh -NoProfile -File delegate.ps1 -Profile review -Mode brainstorm -Persona zoom_out -Repo D:\proj -TaskId bs-zo -TaskFile concept.md
  pwsh -NoProfile -File delegate.ps1 -Agent cursor -Profile council -Seat a -Repo D:\proj -TaskId c1 -TaskFile q.md
  pwsh -NoProfile -File delegate.ps1 -Cleanup -Repo D:\proj -TaskId add-mul
  pwsh -NoProfile -File delegate.ps1 -Agent cursor -Repo D:\proj -TaskId add-mul -TaskFile t.md -NoSandbox
  pwsh -NoProfile -File delegate.ps1 -SandboxCheck
  pwsh -NoProfile -File delegate.ps1 -SandboxCheck -Repo D:\proj
  pwsh -NoProfile -File delegate.ps1 -SandboxCheck -Reserve Z,Y,X -Repo D:\proj
  pwsh -NoProfile -File delegate.ps1 -SandboxCheck -Release
  pwsh -NoProfile -File delegate.ps1 -SandboxEnv -Repo D:\proj
  pwsh -NoProfile -File delegate.ps1 -SandboxRun -Repo D:\proj -Command "pytest -q"
  pwsh -NoProfile -File delegate.ps1 -AgyLogin
  pwsh -NoProfile -File delegate.ps1 -AgyLogout
#>
[CmdletBinding(DefaultParameterSetName = 'Run')]
param(
    [Parameter(ParameterSetName = 'Run')]
    [ValidateSet('cursor', 'agy')] [string]$Agent,

    [Parameter(Mandatory, ParameterSetName = 'Run')]
    [Parameter(ParameterSetName = 'Check')]
    [Parameter(Mandatory, ParameterSetName = 'Env')]
    [Parameter(Mandatory, ParameterSetName = 'SandboxRun')]
    [string]$Repo,

    [Parameter(Mandatory, ParameterSetName = 'Run')]
    [ValidatePattern('^[a-z0-9][a-z0-9-]{0,48}$')] [string]$TaskId,

    [Parameter(ParameterSetName = 'Run')]
    [string]$TaskFile,

    [Parameter(ParameterSetName = 'Run')]
    [Parameter(ParameterSetName = 'Env')]
    [Parameter(ParameterSetName = 'SandboxRun')]
    [string]$Base = 'HEAD',

    [Parameter(ParameterSetName = 'Run')]
    [string]$Resume,

    [Parameter(ParameterSetName = 'Run')]
    [ValidateSet('code', 'code-hard', 'review', 'council')] [string]$Profile = 'code',

    [Parameter(ParameterSetName = 'Run')]
    [ValidatePattern('^[a-z_]+$')] [string]$Persona,   # review profile: personas/<name>.md (EGM goldfish)

    [Parameter(ParameterSetName = 'Run')]
    [ValidatePattern('^[A-Za-z0-9._-]+\.md$')] [string]$Standard,   # review: a file in personas/ (default: personas/standards.json)

    [Parameter(ParameterSetName = 'Run')]
    [ValidateSet('review', 'brainstorm')] [string]$Mode = 'review',

    [Parameter(ParameterSetName = 'Run')]
    [string[]]$TargetFile,                             # extra files copied into the worktree's .xagent/

    [Parameter(ParameterSetName = 'Run')]
    [switch]$KeepRuleFiles,                            # read-only runs: keep AGENTS.md, .cursor/ etc. (they are the target)

    [Parameter(ParameterSetName = 'Run')]
    [ValidatePattern('^[a-z0-9]+$')] [string]$Seat,    # names the read-only worktree and logs (council: a|b|c)

    [Parameter(ParameterSetName = 'Run')]
    [Parameter(ParameterSetName = 'SandboxRun')]
    [ValidatePattern('^[a-z0-9][a-z0-9-]*$')] [string]$Feature,   # written to runs.jsonl and the pid file

    [Parameter(ParameterSetName = 'Run')]
    [string]$Model,

    [Parameter(ParameterSetName = 'Run')]
    [string]$Role,

    [Parameter(ParameterSetName = 'Run')]
    [int]$From = 1,

    [Parameter(ParameterSetName = 'Run')]
    [Parameter(ParameterSetName = 'SandboxRun')]
    [Parameter(ParameterSetName = 'AgyLogin')]
    [ValidateRange(30, 3600)] [int]$TimeoutSec = 900,

    [Parameter(ParameterSetName = 'Run')]
    [switch]$Cleanup,

    [Parameter(ParameterSetName = 'Run')]
    [switch]$Discard,   # with -Cleanup: remove an UNMERGED worker worktree+branch, saving its diff to the run logs

    [Parameter(ParameterSetName = 'Run')]
    [Parameter(ParameterSetName = 'Check')]
    [Parameter(ParameterSetName = 'Env')]
    [Parameter(ParameterSetName = 'SandboxRun')]
    [switch]$NoSandbox,

    [Parameter(Mandatory, ParameterSetName = 'Env')]
    [switch]$SandboxEnv,

    [Parameter(ParameterSetName = 'Env')]
    [switch]$Apply,

    [Parameter(ParameterSetName = 'Env')]
    [string]$Rebuild,

    [Parameter(Mandatory, ParameterSetName = 'SandboxRun')]
    [switch]$SandboxRun,

    [Parameter(Mandatory, ParameterSetName = 'SandboxRun')]
    [string]$Command,

    [Parameter(ParameterSetName = 'SandboxRun')]
    [string]$Worktree,

    [Parameter(Mandatory, ParameterSetName = 'Check')]
    [switch]$SandboxCheck,

    [Parameter(ParameterSetName = 'Check')]
    [string[]]$Reserve,

    [Parameter(ParameterSetName = 'Check')]
    [switch]$Release,

    [Parameter(Mandatory, ParameterSetName = 'AgyLogin')]
    [switch]$AgyLogin,

    [Parameter(Mandatory, ParameterSetName = 'AgyLogout')]
    [switch]$AgyLogout
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
# Decode git's output as UTF-8, not the console code page (437 here), so non-ASCII file names survive (dogfood D14).
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$OutputEncoding = [Text.UTF8Encoding]::new($false)

function Out-Summary([hashtable]$h) { $h | ConvertTo-Json -Depth 6 -Compress; exit 0 }
function Fail([string]$msg, [hashtable]$Extra) {
    $h = [ordered]@{ ok = $false; error = $msg }
    if ($null -ne $Extra) {
        foreach ($k in $Extra.Keys) { $h[$k] = $Extra[$k] }
    }
    $h | ConvertTo-Json -Depth 6 -Compress; exit 1
}
function Invoke-DelegateCursorListModels([string]$Root) {
    $launcher = Join-Path $Root 'cursor-agent.ps1'
    if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) {
        return @{ ok = $false; reason = 'Cursor CLI not found' }
    }
    $stdoutFile = [IO.Path]::GetTempFileName()
    $stderrFile = [IO.Path]::GetTempFileName()
    $prevInvoke = $env:CURSOR_INVOKED_AS
    $env:CURSOR_INVOKED_AS = 'agent.cmd'
    try {
        $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $listArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $launcher, '--list-models')
        $proc = Start-Process -FilePath $exe -ArgumentList $listArgs -PassThru -NoNewWindow `
            -RedirectStandardOutput $stdoutFile -RedirectStandardError $stderrFile
        $finished = $proc.WaitForExit(30000)
        if (-not $finished) {
            try { $proc.Kill($true) } catch { try { Stop-Process -Id $proc.Id -Force -ErrorAction Stop } catch { } }
            try { $proc.WaitForExit(10000) } catch { }
            return @{ ok = $false; reason = 'timed out' }
        }
        $stdout = [IO.File]::ReadAllText($stdoutFile, [Text.UTF8Encoding]::new($false))
        $stderr = [IO.File]::ReadAllText($stderrFile, [Text.UTF8Encoding]::new($false))
        if ($proc.ExitCode -ne 0) {
            return @{ ok = $false; reason = "exit $($proc.ExitCode)" }
        }
        $offered = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($line in (($stdout + "`n" + $stderr) -split "`r?`n")) {
            $t = $line.Trim()
            if (-not $t) { continue }
            $fw = ($t -split '\s+', 2)[0]
            if ($fw) { $null = $offered.Add($fw) }
        }
        if ($offered.Count -eq 0) {
            return @{ ok = $false; reason = 'no models listed' }
        }
        return @{ ok = $true; offered = $offered }
    } finally {
        if ($null -eq $prevInvoke) { Remove-Item -LiteralPath 'Env:CURSOR_INVOKED_AS' -ErrorAction SilentlyContinue }
        else { $env:CURSOR_INVOKED_AS = $prevInvoke }
        if (Test-Path -LiteralPath $stdoutFile) { Remove-Item -LiteralPath $stdoutFile -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $stderrFile) { Remove-Item -LiteralPath $stderrFile -Force -ErrorAction SilentlyContinue }
    }
}

function Get-DelegateAgyFloor {
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [Parameter(Mandatory)][string]$Name
    )
    $agents = $null
    if ($Config.Contains('agents')) { $agents = $Config['agents'] }
    if ($agents -isnot [System.Collections.IDictionary] -or -not $agents.Contains('agy')) { return 5 }
    $agy = $agents['agy']
    if ($agy -isnot [System.Collections.IDictionary] -or -not $agy.Contains($Name)) { return 5 }
    $value = $agy[$Name]
    if ($null -eq $value -or ($value -is [string] -and [string]::IsNullOrWhiteSpace($value))) { return 5 }
    return [int]$value
}

function Get-DelegateAgyRetrySec {
    $raw = [Environment]::GetEnvironmentVariable('XAGENT_AGY_RETRY_SEC')
    if ([string]::IsNullOrWhiteSpace($raw)) { return [double]5 }
    return [double]$raw
}

function Get-DelegateAgyLockWaitSec {
    param(
        [Parameter(Mandatory)][bool]$HasLater,
        [Parameter(Mandatory)][int]$TimeoutSec
    )
    if (-not $HasLater) { return $TimeoutSec }
    $raw = [Environment]::GetEnvironmentVariable('XAGENT_AGY_LOCK_WAIT_SEC')
    if ([string]::IsNullOrWhiteSpace($raw)) { return 30 }
    return [int]$raw
}

# Skip reason for an agy candidate after the shared pinned/disabled/blocked checks, or $null when it may run.
# Models are read once per run. Quota uses agents.agy floors (default 5).
function Get-DelegateAgyPrecheckSkip {
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [Parameter(Mandatory)][string]$Profile,
        [Parameter(Mandatory)][string]$Model
    )
    if (-not (Test-AgyAllowedForProfile -Config $Config -Profile $Profile)) {
        return 'agy: read-only (P7)'
    }
    $loginFolder = Get-AgyLoginFolder
    $tokenPath = Join-Path $loginFolder '.gemini\antigravity-cli\antigravity-oauth-token'
    if (-not (Test-Path -LiteralPath $tokenPath -PathType Leaf)) {
        return 'agy: not signed in; run delegate.ps1 -AgyLogin'
    }
    if ($null -eq $script:agyListed) {
        $script:agyListed = Get-AgyModels -LoginFolder $loginFolder
    }
    $listed = $script:agyListed
    if ($listed -is [System.Collections.IDictionary] -and $listed.Contains('error')) {
        return "agy: models unknown ($($listed['error']))"
    }
    $offered = $false
    foreach ($id in @($listed)) {
        if ([string]::Equals([string]$id, $Model, [StringComparison]::Ordinal)) { $offered = $true; break }
    }
    if (-not $offered) { return 'not offered' }
    $usage = Get-AgyUsage -LoginFolder $loginFolder -RetryDelaySec (Get-DelegateAgyRetrySec)
    $quota = Test-AgyQuotaFloor -Usage $usage `
        -FiveHourFloor (Get-DelegateAgyFloor -Config $Config -Name 'fiveHourFloorPercent') `
        -WeeklyFloor (Get-DelegateAgyFloor -Config $Config -Name 'weeklyFloorPercent')
    if ($quota) { return [string]$quota }
    return $null
}

# Opens xagent.agy. AbandonedMutexException means the previous owner died holding it; that still counts as acquired.
function Wait-DelegateAgyMutex {
    param([Parameter(Mandatory)][int]$WaitSec)
    $m = [Threading.Mutex]::new($false, 'xagent.agy')
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $acquired = $false
    $abandoned = $false
    try {
        $acquired = $m.WaitOne([Math]::Max(0, $WaitSec) * 1000)
    } catch [System.Threading.AbandonedMutexException] {
        $acquired = $true
        $abandoned = $true
    } catch {
        try { $m.Dispose() } catch { }
        throw
    }
    $sw.Stop()
    $waited = [int]$sw.Elapsed.TotalSeconds
    if (-not $acquired) {
        $m.Dispose()
        return @{ acquired = $false; abandoned = $false; waitedSec = $waited }
    }
    $script:agyMutex = $m
    $script:agyMutexHeld = $true
    return @{ acquired = $true; abandoned = $abandoned; waitedSec = $waited }
}

function Start-DelegateAgyProcess {
    param(
        [Parameter(Mandatory)][string]$Worktree,
        [Parameter(Mandatory)][string]$AgyHome,
        [Parameter(Mandatory)][string[]]$Arguments,
        [Parameter(Mandatory)][string]$StdoutPath,
        [Parameter(Mandatory)][string]$StderrPath,
        [Parameter(Mandatory)][int]$TimeoutSec,
        [Parameter(Mandatory)][string]$PidPath,
        [string]$Feature
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Get-AgyExePath
    $psi.WorkingDirectory = $Worktree
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    foreach ($arg in @($Arguments)) { $null = $psi.ArgumentList.Add([string]$arg) }
    foreach ($key in @($psi.Environment.Keys)) { [void]$psi.Environment.Remove($key) }
    foreach ($entry in [Environment]::GetEnvironmentVariables('Process').GetEnumerator()) {
        $psi.Environment[[string]$entry.Key] = [string]$entry.Value
    }
    $psi.Environment['USERPROFILE'] = $AgyHome
    $psi.Environment['HOME'] = $AgyHome
    $psi.Environment['APPDATA'] = Join-Path $AgyHome 'AppData\Roaming'
    $psi.Environment['LOCALAPPDATA'] = Join-Path $AgyHome 'AppData\Local'
    # agy keeps its token in the Windows Credential Manager when it can, and deletes the token file after a host refresh. Force the file.
    $psi.Environment['AGY_CLI_FORCE_FILE_TOKEN_STORAGE'] = '1'

    $proc = [Diagnostics.Process]::Start($psi)
    $timedOut = $false
    $exitCode = -1
    try {
        $outTask = $proc.StandardOutput.ReadToEndAsync()
        $errTask = $proc.StandardError.ReadToEndAsync()
        try {
            $me = Get-Process -Id $PID
            $child = Get-Process -Id $proc.Id
            [ordered]@{
                pid            = $PID
                startTime      = $me.StartTime.ToUniversalTime().ToString('o')
                childPid       = $proc.Id
                childStartTime = $child.StartTime.ToUniversalTime().ToString('o')
                feature        = $(if ($Feature) { $Feature } else { $null })
            } | ConvertTo-Json -Compress | Set-Content -LiteralPath $PidPath -Encoding utf8
        } catch { }
        $finished = $proc.WaitForExit($TimeoutSec * 1000)
        if (-not $finished) {
            $timedOut = $true
            try { $proc.Kill($true) } catch {
                try { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue } catch { }
            }
            $null = $proc.WaitForExit(10000)
        }
        try { $null = $proc.WaitForExit() } catch { }
        $stdout = ''
        $stderr = ''
        try { $stdout = [string]$outTask.GetAwaiter().GetResult() } catch { }
        try { $stderr = [string]$errTask.GetAwaiter().GetResult() } catch { }
        if ($null -eq $stdout) { $stdout = '' }
        if ($null -eq $stderr) { $stderr = '' }
        [IO.File]::WriteAllText($StdoutPath, $stdout, [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText($StderrPath, $stderr, [Text.UTF8Encoding]::new($false))
        if (-not $timedOut) { $exitCode = [int]$proc.ExitCode }
    } finally {
        $proc.Dispose()
    }
    return @{ timedOut = $timedOut; exitCode = $exitCode }
}

function Invoke-Git { param([Parameter(ValueFromRemainingArguments)] $a) $out = & git.exe @a 2>&1; if ($LASTEXITCODE -ne 0) { throw "git $($a -join ' '): $out" }; $out }
function Remove-Worktree([string]$Path) {
    & git.exe -c core.longpaths=true -C $Repo worktree remove --force $Path 2>&1 | Out-Null
    if (Test-Path -LiteralPath $Path) {
        Remove-Item -LiteralPath ('\\?\' + [IO.Path]::GetFullPath($Path)) -Recurse -Force
        & git.exe -C $Repo worktree prune 2>&1 | Out-Null
    }
    if (Test-Path -LiteralPath $Path) { throw "could not remove worktree $Path" }
}
function Quote([string]$s) {
    # MSVCRT/Go command-line escaping: backslashes are literal unless they precede a quote
    if ($s -and $s -notmatch '[\s"]') { return $s }
    $s = [regex]::Replace($s, '(\\*)"', { param($m) ($m.Groups[1].Value * 2) + '\"' })
    $s = [regex]::Replace($s, '(\\+)$', { param($m) $m.Groups[1].Value * 2 })
    '"' + $s + '"'
}

# Project rule files a reviewer must not load: AGENTS.md, CLAUDE.md, GEMINI.md, .cursorrules, and
# anything under .cursor/ or .agents/, at any depth. Only tracked files exist in a fresh worktree.
$ruleFilePattern = '(^|/)(AGENTS\.md|CLAUDE\.md|GEMINI\.md|\.cursorrules)$|(^|/)(\.cursor|\.agents)/'
function Get-RuleFiles([string]$dir) { @(& git -C $dir ls-files 2>$null | Where-Object { $_ -match $ruleFilePattern }) }
function Restore-RuleFiles([string]$dir) {
    # put back any tracked rule file that is missing from the worktree
    $missing = @(& git -C $dir ls-files --deleted 2>$null | Where-Object { $_ -match $ruleFilePattern })
    if ($missing.Count -gt 0) { & git -C $dir checkout HEAD -- @missing 2>&1 | Out-Null }
}

function Import-DelegateSandbox {
    try {
        Import-Module -Name (Join-Path $PSScriptRoot 'Sandbox.psm1') -Force -ErrorAction Stop
    } catch {
        Fail "sandbox: cannot load Sandbox.psm1: $($_.Exception.Message)"
    }
}

function Import-DelegateSandboxEnv {
    Import-DelegateSandbox
    try {
        Import-Module (Join-Path $PSScriptRoot 'SandboxEnv.psm1') -Force -ErrorAction Stop
    } catch {
        Fail "sandbox: cannot load SandboxEnv.psm1: $($_.Exception.Message)"
    }
}

function Get-DelegateNormalizedPath([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    return ([IO.Path]::GetFullPath($Path) -replace '/', '\').TrimEnd('\')
}

function Test-DelegatePathEqual([string]$A, [string]$B) {
    [string]::Equals((Get-DelegateNormalizedPath $A), (Get-DelegateNormalizedPath $B), [StringComparison]::OrdinalIgnoreCase)
}

# $Login is already a full path with the trailing slash trimmed. Do not call GetFullPath on it:
# GetFullPath('C:') is the current directory, not the drive root.
function Test-DelegateAgyLoginDedicated([string]$Login) {
    $full = ([string]$Login).TrimEnd('\', '/')
    if ([string]::IsNullOrWhiteSpace($full)) { return $false }
    $root = [IO.Path]::GetPathRoot($full)
    if (-not [string]::IsNullOrEmpty($root)) {
        if ([string]::Equals($full, $root.TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase)) { return $false }
    }
    if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) {
        $profile = Get-DelegateNormalizedPath $env:USERPROFILE
        if ([string]::Equals($full, $profile, [StringComparison]::OrdinalIgnoreCase)) { return $false }
        $prefix = $full.TrimEnd('\') + '\'
        if ($profile.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { return $false }
    }
    return $true
}

function Add-DelegateVenvExclude([string]$ExcludePath) {
    $parent = Split-Path $ExcludePath -Parent
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    $text = ''
    if (Test-Path -LiteralPath $ExcludePath) {
        $text = [IO.File]::ReadAllText($ExcludePath, [Text.UTF8Encoding]::new($false))
    }
    foreach ($line in @($text -split "`r?`n")) {
        if ($line -ceq '.venv/') { return }
    }
    $append = '.venv/' + "`n"
    if ($text.Length -gt 0 -and -not $text.EndsWith("`n")) { $append = "`n" + $append }
    if (-not (Test-Path -LiteralPath $ExcludePath)) {
        [IO.File]::WriteAllText($ExcludePath, $append, [Text.UTF8Encoding]::new($false))
    } else {
        [IO.File]::AppendAllText($ExcludePath, $append, [Text.UTF8Encoding]::new($false))
    }
}

function Invoke-DelegateSandboxRun {
    param(
        [Parameter(Mandatory)][string]$Repo,
        [Parameter(Mandatory)][string]$Worktree,
        [Parameter(Mandatory)][string]$RunName,
        [Parameter(Mandatory)]$Gate,
        [Parameter(Mandatory)][string]$Command,
        [Parameter(Mandatory)][int]$TimeoutSec,
        [Parameter(Mandatory)][string]$ExcludePath,
        [switch]$IsProbe
    )
    $envPaths = @()
    $extraEnv = @{}
    $pathSuffix = @()
    $notes = @()
    $hasReadyProject = $false
    foreach ($p in @($Gate.projects)) {
        if ([string]$p.status -ceq 'ready') { $hasReadyProject = $true; break }
    }
    try {
        if (@($Gate.projects).Count -gt 0 -and $hasReadyProject) {
            Add-DelegateVenvExclude -ExcludePath $ExcludePath
            $links = Add-SandboxEnvLinks -Repo $Repo -Worktree $Worktree -Projects $Gate.projects
            $envPaths = @($links.envPaths)
            $extraEnv = $links.extraEnv
            $pathSuffix = @($links.pathSuffix)
            $notes = @($links.notes)
        }
        $res = Invoke-SandboxCommand -Repo $Repo -Worktree $Worktree -RunName $RunName -Command $Command -TimeoutSec $TimeoutSec `
            -EnvPaths $envPaths -ExtraEnv $extraEnv -PathSuffix $pathSuffix
        return [ordered]@{
            ok       = $true
            status   = $res.status
            exitCode = $res.exitCode
            output   = @($res.output)
            tail     = @($res.tail)
            seconds  = $res.seconds
            notes    = @($notes)
        }
    } finally {
        if ($IsProbe -and (Split-Path $Worktree -Leaf) -like '.probe-*') {
            if (Test-Path -LiteralPath $Worktree) {
                Remove-SandboxEnvLinks -Worktree $Worktree | Out-Null
                try { Remove-Worktree $Worktree } catch { }
            }
        }
    }
}

# ---------- sandbox check ----------
# Runs before $Repo is resolved and before the -Agent and -TaskFile guards.
if ($PSCmdlet.ParameterSetName -eq 'Check') {
    if ($Reserve -and $Release) { Fail '-Reserve and -Release cannot be used together' }
    if ($NoSandbox) { Fail '-NoSandbox cannot be used with -SandboxCheck' }
    Import-DelegateSandbox
    if ($Release) {
        try {
            $released = Remove-SandboxLetters
        } catch {
            Fail $_.Exception.Message
        }
        @{ ok = $true; release = $released } | ConvertTo-Json -Depth 6 -Compress
        exit 0
    }
    if ($Reserve) {
        # pwsh -File passes "Z,Y,X" as one string, not an array: split it here.
        $Reserve = [string[]]@($Reserve | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        try {
            Set-SandboxLetters -Letters $Reserve | Out-Null
        } catch {
            Fail $_.Exception.Message
        }
    }
    $check = [ordered]@{ ok = $false; support = $null; runtime = $null; canary = $null }
    $checkError = $null
    try {
        $support = Test-SandboxSupport
        $check.support = $support
        if ($support.ok) {
            Initialize-SandboxLetters | Out-Null
            $check.runtime = Get-SandboxRuntime
            if (-not [string]::IsNullOrWhiteSpace($Repo)) {
                $repoPath = (Resolve-Path -LiteralPath $Repo).Path
                $check.canary = Invoke-SandboxCanary -Repo $repoPath
            } else {
                $check.canary = 'skipped (pass -Repo)'
            }
        } else {
            $check.runtime = $null
            $check.canary = 'skipped (support check failed)'
        }
    } catch {
        $checkError = $_.Exception.Message
        $check.error = $checkError
    }
    $supportOk = $false
    if ($null -ne $check.support) { $supportOk = [bool]$check.support.ok }
    $canaryOk = $false
    if ($check.canary -eq 'skipped (pass -Repo)') {
        $canaryOk = $true
    } elseif ($null -ne $check.canary -and $check.canary -isnot [string]) {
        $canaryProp = $check.canary.PSObject.Properties['ok']
        if ($null -ne $canaryProp -and [bool]$canaryProp.Value) { $canaryOk = $true }
    }
    $check.ok = [bool]($supportOk -and $null -ne $check.runtime -and [string]::IsNullOrEmpty($checkError) -and $canaryOk)
    $check | ConvertTo-Json -Depth 8 -Compress
    if ($check.ok) { exit 0 }
    exit 1
}

# ---------- agy login / logout ----------
# Before $Repo is resolved. Neither branch writes runs.jsonl or a pid file.
if ($PSCmdlet.ParameterSetName -eq 'AgyLogin') {
    $agyTimeout = 900
    if ($PSBoundParameters.ContainsKey('TimeoutSec')) { $agyTimeout = $TimeoutSec }
    try {
        Import-Module -Name (Join-Path $PSScriptRoot 'AgyUsage.psm1') -Force -ErrorAction Stop
        Import-DelegateSandbox
        $result = Invoke-SandboxAgyLogin -TimeoutSec $agyTimeout -OnWaiting {
            param($Url, $CodeFile)
            $waiting = [ordered]@{ status = 'waiting'; url = [string]$Url; codeFile = [string]$CodeFile }
            [Console]::Out.WriteLine(($waiting | ConvertTo-Json -Compress))
            [Console]::Out.Flush()
        }
        $line = [ordered]@{ status = [string]$result.status }
        if ($line.status -ne 'signed-in') {
            $err = ''
            if ($result -is [System.Collections.IDictionary] -and $result.Contains('error') -and $null -ne $result['error']) {
                $err = [string]$result['error']
            }
            $line.error = $err
        }
        $line | ConvertTo-Json -Compress
        if ($line.status -eq 'signed-in') { exit 0 }
        exit 1
    } catch {
        [ordered]@{ status = 'failed'; error = [string]$_.Exception.Message } | ConvertTo-Json -Compress
        exit 1
    }
}

if ($PSCmdlet.ParameterSetName -eq 'AgyLogout') {
    try {
        Import-Module -Name (Join-Path $PSScriptRoot 'AgyUsage.psm1') -Force -ErrorAction Stop
        $login = Get-AgyLoginFolder
        if (-not (Test-DelegateAgyLoginDedicated $login)) {
            [ordered]@{ status = 'failed'; error = "agy login folder must be a dedicated folder: $login" } | ConvertTo-Json -Compress
            exit 1
        }
        if (Test-Path -LiteralPath $login) {
            Remove-Item -LiteralPath $login -Recurse -Force
        }
        [ordered]@{ status = 'signed-out' } | ConvertTo-Json -Compress
        exit 0
    } catch {
        [ordered]@{ status = 'failed'; error = [string]$_.Exception.Message } | ConvertTo-Json -Compress
        exit 1
    }
}

# ---------- resolve repo & worktree paths ----------
if (-not (Test-Path -LiteralPath $Repo -PathType Container)) { Fail "-Repo not found: $Repo" }
$Repo = (Resolve-Path -LiteralPath $Repo).Path.TrimEnd('\')
$top = @(& git -C $Repo rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or $top.Count -eq 0) { Fail "-Repo is not a git repo: $Repo" }
$top = "$($top[0])" -replace '/', '\'
# git and Resolve-Path can spell the same directory differently (subst or mount).
# --show-prefix is empty only at the worktree root, so a subdirectory still fails.
$prefixOut = @(& git -C $Repo rev-parse --show-prefix 2>$null)
if ($LASTEXITCODE -ne 0) { Fail "-Repo is not a git repo: $Repo" }
$prefixText = (($prefixOut | ForEach-Object { "$_" }) -join '').Trim()
if ($prefixText) { Fail "Repo must be the top level of a git repo (got $top)" }

$repoName = Split-Path $Repo -Leaf
$wtRoot = Join-Path (Split-Path $Repo -Parent) "$repoName.xagent"
# keep .xagent/ out of git status in every worktree (info/exclude is shared)
$commonDir = (Invoke-Git -C $Repo rev-parse --git-common-dir | Select-Object -First 1)
if (-not [IO.Path]::IsPathRooted($commonDir)) { $commonDir = Join-Path $Repo $commonDir }
$exclude = Join-Path $commonDir 'info\exclude'
New-Item -ItemType Directory -Force (Split-Path $exclude) | Out-Null
if (-not (Test-Path $exclude) -or -not (Select-String -LiteralPath $exclude -SimpleMatch '.xagent/' -Quiet)) {
    Add-Content -LiteralPath $exclude -Value '.xagent/'
}

if ($PSCmdlet.ParameterSetName -eq 'Env') {
    if ($NoSandbox) { Fail '-NoSandbox cannot be used with -SandboxEnv' }
    if ($Rebuild -and -not $Apply) { Fail '-Rebuild requires -Apply' }
    Import-DelegateSandboxEnv
    try {
        if (-not $Apply) {
            $r = Get-SandboxEnvReport -Repo $Repo -Ref $Base
            $r | ConvertTo-Json -Depth 8 -Compress
            exit 0
        }
        if ($Rebuild) {
            $a = Invoke-SandboxEnvApply -Repo $Repo -Ref $Base -Rebuild $Rebuild
        } else {
            $a = Invoke-SandboxEnvApply -Repo $Repo -Ref $Base
        }
        $r = Get-SandboxEnvReport -Repo $Repo -Ref $Base
        $r['built'] = @($a.built)
        $r['failedNow'] = @($a.failedNow)
        $r['pruned'] = @($a.pruned)
        if ($a.warning -is [string] -and -not [string]::IsNullOrEmpty($a.warning)) {
            if ($r.Contains('warning') -and $r.warning) { $r['warning'] = "$($r.warning); $($a.warning)" }
            else { $r['warning'] = $a.warning }
        }
        $r | ConvertTo-Json -Depth 8 -Compress
        exit 0
    } catch {
        Fail $_.Exception.Message
    }
}

if ($PSCmdlet.ParameterSetName -eq 'SandboxRun') {
    if ($NoSandbox) { Fail '-NoSandbox cannot be used with -SandboxRun' }
    Import-DelegateSandboxEnv
    $hex = [guid]::NewGuid().ToString('N').Substring(0, 8)
    $runWt = $null
    $gateSha = $null
    $isProbe = $false
    if ($Worktree) {
        if ($PSBoundParameters.ContainsKey('Base')) { Fail '-Worktree cannot be used with -Base' }
        if (-not (Test-Path -LiteralPath $Worktree -PathType Container)) { Fail "sandbox: worktree not found: $Worktree" }
        $repoNorm = Get-DelegateNormalizedPath $Repo
        $wtNorm = Get-DelegateNormalizedPath $Worktree
        if (Test-DelegatePathEqual $wtNorm $repoNorm) { Fail "sandbox: -Worktree must not be the repo's own checkout" }
        $repoCommonRaw = @(& git.exe -C $Repo rev-parse --git-common-dir 2>$null)
        if ($LASTEXITCODE -ne 0) { Fail "sandbox: $Worktree is not a worktree of $Repo" }
        $repoCommon = "$($repoCommonRaw | Select-Object -First 1)".Trim()
        if (-not [IO.Path]::IsPathRooted($repoCommon)) { $repoCommon = Join-Path $Repo $repoCommon }
        $repoCommon = Get-DelegateNormalizedPath $repoCommon
        $wtTopRaw = @(& git.exe -C $Worktree rev-parse --show-toplevel 2>$null)
        if ($LASTEXITCODE -ne 0 -or $wtTopRaw.Count -eq 0) { Fail "sandbox: $Worktree is not a worktree of $Repo" }
        $wtCommonRaw = @(& git.exe -C $Worktree rev-parse --git-common-dir 2>$null)
        if ($LASTEXITCODE -ne 0 -or $wtCommonRaw.Count -eq 0) { Fail "sandbox: $Worktree is not a worktree of $Repo" }
        $wtTop = Get-DelegateNormalizedPath ("$($wtTopRaw | Select-Object -First 1)".Trim())
        $wtCommon = "$($wtCommonRaw | Select-Object -First 1)".Trim()
        if (-not [IO.Path]::IsPathRooted($wtCommon)) { $wtCommon = Join-Path $Worktree $wtCommon }
        $wtCommon = Get-DelegateNormalizedPath $wtCommon
        if (-not (Test-DelegatePathEqual $wtTop $wtNorm) -or -not (Test-DelegatePathEqual $wtCommon $repoCommon)) {
            Fail "sandbox: $Worktree is not a worktree of $Repo"
        }
        $runWt = $wtNorm
        $headOut = @(& git.exe -C $Worktree rev-parse HEAD 2>$null)
        if ($LASTEXITCODE -ne 0) { Fail "sandbox: cannot read the worktree HEAD in $Worktree" }
        $gateSha = ("$($headOut | Select-Object -First 1)").Trim()
    } else {
        $shaOut = @(& git.exe -C $Repo rev-parse --verify "$Base^{commit}" 2>&1)
        if ($LASTEXITCODE -ne 0) { Fail "sandbox: cannot read $Base in $Repo" }
        $gateSha = ("$($shaOut | Select-Object -First 1)").Trim()
    }
    $pidFile = $null
    try {
        $g = Test-SandboxEnvReady -Repo $Repo -Commit $gateSha
        if (-not $g.ready) {
            [ordered]@{
                ok       = $true
                status   = 'environment-missing'
                exitCode = $null
                output   = @()
                seconds  = 0
                message  = $g.message
                projects = @($g.projects)
                proposal = $g.proposal
            } | ConvertTo-Json -Depth 8 -Compress
            exit 0
        }
        $runsDir = Join-Path $Repo '.xagent\runs'
        New-Item -ItemType Directory -Force -Path $runsDir | Out-Null
        $sweep = Remove-SandboxStaleProbes -Repo $Repo -WtRoot $wtRoot -RunsDir $runsDir
        $pidFile = Join-Path $runsDir "probe-$hex.pid"
        $me = Get-Process -Id $PID
        $pidBody = [ordered]@{
            pid       = $PID
            startTime = $me.StartTime.ToUniversalTime().ToString('o')
        }
        if ($PSBoundParameters.ContainsKey('Feature')) { $pidBody['feature'] = $Feature }
        $pidBody | ConvertTo-Json -Compress | Set-Content -LiteralPath $pidFile -Encoding utf8
        if (-not $Worktree) {
            $isProbe = $true
            $runWt = Join-Path $wtRoot ".probe-$hex"
            # pid file must exist before the probe worktree directory (stale sweep on other starts).
            New-Item -ItemType Directory -Force $wtRoot | Out-Null
            Invoke-Git -C $Repo worktree add --detach $runWt $gateSha | Out-Null
        }
        $helperParams = @{
            Repo         = $Repo
            Worktree     = $runWt
            RunName      = "probe-$hex"
            Gate         = $g
            Command      = $Command
            TimeoutSec   = $TimeoutSec
            ExcludePath  = $exclude
        }
        if ($isProbe) { $helperParams['IsProbe'] = $true }
        $out = Invoke-DelegateSandboxRun @helperParams
        $sweepNotes = @(
            foreach ($leaf in @($sweep.removed)) { "removed stale probe worktree $leaf" }
        ) + @($sweep.notes)
        $out['notes'] = @($out.notes) + $sweepNotes
        $out | ConvertTo-Json -Depth 8 -Compress
        exit 0
    } catch {
        Fail $_.Exception.Message
    } finally {
        if ($pidFile -and (Test-Path -LiteralPath $pidFile)) {
            Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
        }
    }
}

$wt = Join-Path $wtRoot $TaskId
$branch = "xagent/$TaskId"
$runDir = Join-Path $Repo ".xagent\runs\$TaskId"

# ---------- model profile ----------
$skillDir = Split-Path $PSScriptRoot -Parent
Import-Module -Name (Join-Path $PSScriptRoot 'Roles.psm1') -Force -ErrorAction Stop
Import-Module -Name (Join-Path $PSScriptRoot 'AgyUsage.psm1') -Force -ErrorAction Stop
$cfg = Read-ModelsConfig
$prof = $cfg.profiles.$Profile
$readOnly = [bool]$prof.readOnly
$isReview = ($Profile -eq 'review')
$suffix = if ($Seat) { $Seat } elseif ($Agent) { $Agent } else { 'cursor' }
if ($readOnly) {
    # read-only runs (review, council seats) each get a detached, throwaway worktree
    $wt = Join-Path $wtRoot "$TaskId-$suffix"
    $branch = $null
}

# ---------- cleanup mode ----------
if ($Cleanup) {
    function Remove-DelegateEnvLinks([string]$Path) {
        if (-not (Test-Path -LiteralPath $Path)) { return }
        try { Import-Module (Join-Path $PSScriptRoot 'SandboxEnv.psm1') -Force -ErrorAction Stop } catch { return }
        Remove-SandboxEnvLinks -Worktree $Path | Out-Null
    }
    $notes = @()
    # read-only worktrees of this task: <TaskId>-<label>, detached. The label has no '-', so the
    # read-only worktrees of a longer task id (<TaskId>-pc-cursor) are never matched.
    $detached = @{}
    $cur = $null
    foreach ($l in @(& git -C $Repo worktree list --porcelain 2>$null)) {
        if ($l -like 'worktree *') { $cur = ($l.Substring(9) -replace '/', '\').TrimEnd('\') }
        elseif ($l -eq 'detached' -and $cur) { $detached[$cur.ToLowerInvariant()] = $true }
    }
    $prefix = [regex]::Escape($TaskId)
    foreach ($d in @(Get-ChildItem -LiteralPath $wtRoot -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match "^$prefix-[a-z0-9]+$" })) {
        $cwt = $d.FullName.TrimEnd('\')
        if (-not $detached.ContainsKey($cwt.ToLowerInvariant())) { continue }   # a worker worktree of another task
        Remove-DelegateEnvLinks $cwt
        Restore-RuleFiles $cwt
        $dirty = @(& git -C $cwt status --porcelain --untracked-files=no 2>$null)
        if ($dirty.Count -gt 0) { Fail "Read-only worktree $cwt has tracked changes (read-only violation?); inspect before removing" }
        Remove-Worktree $cwt | Out-Null; $notes += "removed read-only worktree $cwt"
    }
    if ($readOnly) { Out-Summary @{ ok = $true; cleanup = $notes } }
    $wt = Join-Path $wtRoot $TaskId
    if ($Discard) {
        # explicit throw-away of an unmerged worker branch (e.g. a failed attempt); keep its diff in the logs
        if (Test-Path $wt) {
            New-Item -ItemType Directory -Force $runDir | Out-Null
            $patch = Join-Path $runDir ("discarded-{0}.patch" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
            Remove-DelegateEnvLinks $wt
            & git -C $wt add -A -- . ':!.xagent' 2>$null | Out-Null
            & git -C $wt diff --cached HEAD | Set-Content -LiteralPath $patch
            Remove-Worktree $wt | Out-Null; $notes += "discarded worktree $wt (diff saved to $patch)"
        }
        & git -C $Repo branch -D $branch 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { $notes += "deleted branch $branch" }
        Out-Summary @{ ok = $true; cleanup = $notes }
    }
    if (Test-Path $wt) {
        Remove-DelegateEnvLinks $wt
        $dirtyTracked = @(& git -C $wt status --porcelain --untracked-files=no 2>$null)
        & git -C $Repo merge-base --is-ancestor $branch HEAD 2>$null
        $merged = ($LASTEXITCODE -eq 0)
        if ($dirtyTracked.Count -gt 0) { Fail "Worktree $wt has uncommitted changes to tracked files; not removing" }
        if (-not $merged) { Fail "Branch $branch is not merged into $Repo HEAD; not removing worktree" }
        # merged + no tracked changes: only untracked leftovers (__pycache__, .xagent logs) remain
        Remove-Worktree $wt | Out-Null; $notes += "removed worktree $wt"
    }
    & git -C $Repo branch -d $branch 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) { $notes += "deleted merged branch $branch" }
    else { $notes += "branch $branch kept (not merged, or missing); delete manually with git branch -D if intended" }
    Out-Summary @{ ok = $true; cleanup = $notes }
}

if ($PSBoundParameters.ContainsKey('Role') -and ($PSBoundParameters.ContainsKey('Agent') -or $PSBoundParameters.ContainsKey('Model'))) {
    Fail '-Role cannot be combined with -Agent or -Model'
}
if ($PSBoundParameters.ContainsKey('Model') -and $PSBoundParameters.ContainsKey('From')) {
    Fail '-From cannot be combined with -Model'
}
if ($Agent -eq 'agy' -and $PSBoundParameters.ContainsKey('Model')) {
    if (-not $NoSandbox) { Fail '-Agent agy -Model needs -NoSandbox (debug only); use a role' }
    if (-not (Test-AgyAllowedForProfile -Config $cfg -Profile $Profile)) {
        Fail '-Agent agy: read-only profiles only (P7)'
    }
}
if ($Mode -eq 'brainstorm' -and $Profile -ne 'review') {
    Fail '-Mode brainstorm requires -Profile review'
}
if ($Mode -eq 'brainstorm' -and $PSBoundParameters.ContainsKey('Standard')) {
    Fail '-Standard does not apply to -Mode brainstorm'
}
if (-not $TaskFile) { Fail '-TaskFile is required' }
if (-not (Test-Path -LiteralPath $TaskFile -PathType Leaf)) { Fail "-TaskFile not found: $TaskFile" }
$TaskFile = (Resolve-Path -LiteralPath $TaskFile).Path

$sandboxNotes = @()
$cursorRoot = if ($env:XAGENT_CURSOR_ROOT) { $env:XAGENT_CURSOR_ROOT } else { Join-Path $env:LOCALAPPDATA 'cursor-agent' }
$roleName = $null
$candidateIndex = $null
$fallbacks = @()
$cursorOffered = $null
$agyMutex = $null
$agyMutexHeld = $false
$waitingForAgySec = 0
$script:agyListed = $null

try {
if ($PSBoundParameters.ContainsKey('Model')) {
    if (-not $Agent) { Fail '-Agent is required with -Model (cursor)' }
} else {
    try {
        $roleName = Get-DefaultRole -Config $cfg -Profile $Profile -Persona $Persona -Seat $Seat -Role $Role
        $candidates = Resolve-RoleCandidates -Config $cfg -Role $roleName -From $From
    } catch {
        Fail $_.Exception.Message
    }
    $pinnedAgent = if ($PSBoundParameters.ContainsKey('Agent')) { $Agent } else { $null }
    $picked = $null
    $candList = @($candidates)
    for ($ci = 0; $ci -lt $candList.Count; $ci++) {
        $cand = $candList[$ci]
        $cAgent = [string]$cand.agent
        $cModel = [string]$cand.model
        $skipReason = $null
        if ($pinnedAgent -and $cAgent -cne $pinnedAgent) {
            $skipReason = 'agent pinned'
        } elseif (-not (Get-AgentEnabled -Config $cfg -Agent $cAgent)) {
            $skipReason = 'agent disabled'
        } elseif (Test-ModelBlocked -Config $cfg -Model $cModel) {
            $skipReason = 'blocked'
        } elseif ($cAgent -ceq 'agy') {
            $skipReason = Get-DelegateAgyPrecheckSkip -Config $cfg -Profile $Profile -Model $cModel
            if (-not $skipReason) {
                $hasLater = ($ci + 1) -lt $candList.Count
                $waitSec = Get-DelegateAgyLockWaitSec -HasLater ([bool]$hasLater) -TimeoutSec $TimeoutSec
                $lockResult = Wait-DelegateAgyMutex -WaitSec $waitSec
                if ($lockResult.abandoned) { $sandboxNotes += 'agy lock was abandoned by a dead run' }
                if ([int]$lockResult.waitedSec -gt 0) { $waitingForAgySec += [int]$lockResult.waitedSec }
                if (-not $lockResult.acquired) {
                    if ($hasLater) {
                        $skipReason = 'agy: busy'
                    } else {
                        $busyExtra = $null
                        if ($waitingForAgySec -gt 0) { $busyExtra = @{ waitingForAgySec = [int]$waitingForAgySec } }
                        Fail 'agy: busy' $busyExtra
                    }
                }
            }
        } elseif ($cAgent -ceq 'cursor') {
            if ($null -eq $cursorOffered) {
                $listed = Invoke-DelegateCursorListModels -Root $cursorRoot
                if ($listed.ok) {
                    $cursorOffered = $listed.offered
                } else {
                    $cursorOffered = $false
                    $noteReason = [string]$listed.reason
                    if ($noteReason -eq 'timed out') { $sandboxNotes += 'list-models failed: timed out' }
                    elseif ($noteReason -like 'exit *') { $sandboxNotes += "list-models failed: $noteReason" }
                    elseif ($noteReason -eq 'no models listed') { $sandboxNotes += 'list-models failed: no models listed' }
                    else { $sandboxNotes += "list-models failed: $noteReason" }
                }
            }
            if ($cursorOffered -is [System.Collections.Generic.HashSet[string]] -and -not $cursorOffered.Contains($cModel)) {
                $skipReason = 'not offered'
            }
        }
        if ($skipReason) {
            $fallbacks += [ordered]@{ agent = $cAgent; model = $cModel; reason = $skipReason }
            continue
        }
        $picked = $cand
        break
    }
    if (-not $picked) {
        $noneExtra = @{ role = $roleName; candidate = $null; fallbacks = @($fallbacks) }
        if ($waitingForAgySec -gt 0) { $noneExtra['waitingForAgySec'] = [int]$waitingForAgySec }
        Fail "role ${roleName}: no usable candidate" $noneExtra
    }
    $Agent = [string]$picked.agent
    $Model = [string]$picked.model
    $candidateIndex = [int]$picked.index
}
$blockedPatterns = @()
if ($cfg.Contains('blockedModelPatterns')) { $blockedPatterns = @($cfg['blockedModelPatterns']) }
if ($PSBoundParameters.ContainsKey('Model')) {
    foreach ($pat in $blockedPatterns) {
        if ($pat -isnot [string] -or [string]::IsNullOrEmpty($pat)) { continue }
        if ($Model -match $pat) { Fail "Model '$Model' is blocked by models.json (pattern '$pat')" }
    }
}
if ($PSBoundParameters.ContainsKey('Model') -and $Agent -ceq 'agy') {
    $lockResult = Wait-DelegateAgyMutex -WaitSec $TimeoutSec
    if ($lockResult.abandoned) { $sandboxNotes += 'agy lock was abandoned by a dead run' }
    if ([int]$lockResult.waitedSec -gt 0) { $waitingForAgySec += [int]$lockResult.waitedSec }
    if (-not $lockResult.acquired) {
        $busyExtra = $null
        if ($waitingForAgySec -gt 0) { $busyExtra = @{ waitingForAgySec = [int]$waitingForAgySec } }
        Fail 'agy: busy' $busyExtra
    }
}
# Read-only worktree label: -Seat, otherwise the candidate that actually runs (cursor or agy).
if (-not $Seat) { $suffix = if ($Agent) { $Agent } else { 'cursor' } }
if ($readOnly) {
    $wt = Join-Path $wtRoot "$TaskId-$suffix"
    $branch = $null
}
$targets = @()
foreach ($t in @($TargetFile | Where-Object { $_ } | ForEach-Object { $_ -split ',' } | Where-Object { $_.Trim() })) {
    if (-not (Test-Path -LiteralPath $t.Trim() -PathType Leaf)) { Fail "-TargetFile not found: $t" }
    $targets += (Resolve-Path -LiteralPath $t.Trim()).Path
}
$personaFile = $null; $stdFile = $null
if ($isReview) {
    if (-not $Persona) { Fail "-Profile review requires -Persona (one of: $((Get-ChildItem (Join-Path $skillDir 'personas') -Filter *.md | Where-Object { $_.Name -ne 'README.md' -and $_.Name -notlike '*-standard.md' } | ForEach-Object BaseName) -join ', '))" }
    $personaFile = Join-Path $skillDir "personas\$Persona.md"
    if (-not (Test-Path $personaFile)) { Fail "Persona not found: $personaFile" }
    # standard: -Standard, else the persona's default in personas/standards.json, else none
    $std = $Standard
    if ($Mode -ne 'brainstorm') {
        if (-not $std) {
            $stdMap = Get-Content -Raw -LiteralPath (Join-Path $skillDir 'personas\standards.json') | ConvertFrom-Json
            if ($stdMap.PSObject.Properties[$Persona]) { $std = $stdMap.$Persona }
        }
        if ($std) {
            $stdFile = Join-Path $skillDir "personas\$std"
            if (-not (Test-Path -LiteralPath $stdFile)) { Fail "Standard not found: $stdFile" }
        }
    }
}

$envGate = $null; $envLinks = $null; $gateSha = $null
# ---------- sandbox setup (before any worktree, so a failure leaves none) ----------
$sandboxed = -not $NoSandbox
$runtime = $null
if ($sandboxed) {
    Import-DelegateSandbox
    try {
        if ($Agent -ceq 'agy') { $support = Test-SandboxSupport -SkipCursor }
        else { $support = Test-SandboxSupport }
    } catch {
        Fail $_.Exception.Message
    }
    if (-not $support.ok) { Fail ('sandbox: ' + (@($support.problems) -join '; ')) }
    try {
        Initialize-SandboxLetters | Out-Null
        if ($Agent -ceq 'cursor') { $runtime = Get-SandboxRuntime }
    } catch {
        Fail $_.Exception.Message
    }
    if (-not $readOnly) {
        if (Test-Path $wt) { try { $gateSha = (Invoke-Git -C $wt rev-parse HEAD | Select-Object -First 1).Trim() } catch { Fail "sandbox: cannot read the worktree HEAD in $wt" } }
        else {
            $branchSha = @(& git.exe -C $Repo rev-parse --verify --quiet "refs/heads/$branch" 2>$null)
            if ($LASTEXITCODE -eq 0) { $gateSha = ("$($branchSha | Select-Object -First 1)").Trim() }
            else {
                $baseShaOut = @(& git.exe -C $Repo rev-parse --verify "$Base^{commit}" 2>&1)
                if ($LASTEXITCODE -ne 0) { Fail "sandbox: cannot read $Base in $Repo" }
                $gateSha = ("$($baseShaOut | Select-Object -First 1)").Trim()
            }
        }
        Import-DelegateSandboxEnv
        try { $envGate = Test-SandboxEnvReady -Repo $Repo -Commit $gateSha } catch { Fail $_.Exception.Message }
        if (-not $envGate.ready) { Fail $envGate.message }
    }
}

# ---------- create or reuse worktree ----------
$created = $false
if (-not (Test-Path $wt)) {
    New-Item -ItemType Directory -Force $wtRoot | Out-Null
    if ($readOnly) { Invoke-Git -C $Repo worktree add --detach $wt $Base | Out-Null }
    else {
        & git -C $Repo rev-parse --verify --quiet "refs/heads/$branch" | Out-Null
        if ($LASTEXITCODE -eq 0) { Invoke-Git -C $Repo worktree add $wt $branch | Out-Null }
        else { Invoke-Git -C $Repo worktree add -b $branch $wt $Base | Out-Null }
    }
    $created = $true
}
$wtTop = ("$((Invoke-Git -C $wt rev-parse --show-toplevel | Select-Object -First 1))").Trim() -replace '/', '\'
$repoTop = ("$((Invoke-Git -C $Repo rev-parse --show-toplevel | Select-Object -First 1))").Trim() -replace '/', '\'
$wtPrefix = ("$((Invoke-Git -C $wt rev-parse --show-prefix | Select-Object -First 1))").Trim()
# Same directory can be spelled two ways (the mount and the path git stores). Reject a
# subdirectory, and reject a worktree that is the repo itself.
if ($wtPrefix -or ($wtTop.TrimEnd('\') -eq $repoTop.TrimEnd('\'))) {
    Fail "Safety check failed: worktree toplevel is $wtTop, expected $wt"
}

if ($null -ne $envGate) {
    $hasReadyProject = $false
    foreach ($p in @($envGate.projects)) {
        if ([string]$p.status -ceq 'ready') { $hasReadyProject = $true; break }
    }
    if ($hasReadyProject) {
        Add-DelegateVenvExclude -ExcludePath $exclude
        try { $envLinks = Add-SandboxEnvLinks -Repo $Repo -Worktree $wt -Projects $envGate.projects } catch { Fail $_.Exception.Message }
    }
}

# ---------- hand-off files ----------
$xDir = Join-Path $wt '.xagent'
New-Item -ItemType Directory -Force $xDir, $runDir | Out-Null
# baseSha: the commit the worktree was created from (kept across resumed runs)
$baseFile = Join-Path $xDir 'base.sha'
if ($created -or -not (Test-Path $baseFile)) {
    $bs = if ($created) { Invoke-Git -C $wt rev-parse HEAD | Select-Object -First 1 }
          else { Invoke-Git -C $wt merge-base HEAD $Base | Select-Object -First 1 }
    Set-Content -LiteralPath $baseFile -Value $bs
}
$baseSha = (Get-Content -LiteralPath $baseFile | Select-Object -First 1).Trim()

$contract = 'Work only inside this directory. Do NOT git commit or git push. ' +
            'When finished, write a JSON object to .xagent/result.json with keys: status (done|blocked|partial), summary (describe what you did in THIS run), files_changed (array), tests_run (command and pass/fail), open_questions (array). ' +
            'Also reply with that same JSON object as your final message.'
# In the sandbox the workspace is a drive letter mapped onto the worktree; Cursor's file tools refuse an
# absolute path on it ("resolves through a symlinked parent"), and relative paths work.
if ($sandboxed) { $contract += ' Give file tools paths relative to this directory, not absolute paths.' }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
# Unique file name per run: a resumed worker must not assume it already read it.
$taskName = "task-$stamp.md"
if ($isReview) {
    if ($Mode -eq 'brainstorm') {
        $parts = @((Get-Content -Raw -LiteralPath $personaFile), "`n---`n# Caller parameters`n`nMode: BRAINSTORM`n")
        $parts += "`n---`n# Feature concept (FeatureConcept: brainstorm this; the repository is available read-only for context)`n`n" + (Get-Content -Raw -LiteralPath $TaskFile)
    } else {
        $parts = @((Get-Content -Raw -LiteralPath $personaFile), "`n---`n# Caller parameters`n`nMode: REVIEW`n")
        if ($stdFile) {
            $parts += "Target Standard (follow it; this is the standard the persona refers to, including any resources/document_standards/ path):`n`n" + (Get-Content -Raw -LiteralPath $stdFile)
        }
        # Preflight reviewers see the task file but not what the harness adds when a worker runs it (dogfood D4).
        $parts += "Harness context: if the target is a worker task file, the worker that runs it also receives this fixed instruction from the harness, so do not report its contents as missing from the task: `"$contract`" The worker runs in an isolated git worktree of this repository, in PowerShell on Windows."
        $parts += "`n---`n# Target document (review this; the repository is available read-only for context)`n`n" + (Get-Content -Raw -LiteralPath $TaskFile)
    }
    Set-Content -LiteralPath (Join-Path $xDir $taskName) -Value ($parts -join "`n")
} else {
    Copy-Item -LiteralPath $TaskFile -Destination (Join-Path $xDir $taskName) -Force
}
$targetNames = @()
foreach ($t in $targets) {
    $n = Split-Path $t -Leaf
    Copy-Item -LiteralPath $t -Destination (Join-Path $xDir $n) -Force
    $targetNames += ".xagent/$n"
}
$targetNote = if ($targetNames.Count -gt 0) { " The caller also copied these files for you to read: $($targetNames -join ', ')." } else { '' }
$resultFile = Join-Path $xDir 'result.json'
Remove-Item -LiteralPath $resultFile -Force -ErrorAction SilentlyContinue

$councilContract = 'This is a READ-ONLY consultation: do NOT create, modify or delete any files, and do not run commands that change state. ' +
            'You may read any file in this repository for context. Think independently and be candid; disagreement is valuable, agreement for its own sake is not. ' +
            'Critique first: find the weakest points, edge cases and blind spots before affirming anything; earn your agreement. No flattery or validating adjectives. ' +
            'Reply ONLY with a JSON object with keys: position, reasoning, risks (array), objections (array), missed_considerations (array), confidence (low|medium|high), would_change_mind_if, changed_position (boolean).'
$prompt = if ($isReview -and $Mode -eq 'brainstorm') {
    "Read .xagent/$taskName. It starts with your reviewer persona and instructions, followed by the caller parameters and a feature concept.$targetNote " +
    "Follow the persona's BRAINSTORM instructions exactly. This is READ-ONLY: do not create, modify or delete files. Reply with your full brainstorm report as your final message."
} elseif ($isReview) {
    "Read .xagent/$taskName. It starts with your reviewer persona and instructions, followed by the caller parameters and the target document.$targetNote " +
    'Follow the persona exactly. This is READ-ONLY: do not create, modify or delete files. Reply with your full review report as your final message.'
} elseif ($readOnly -and $Resume) {
    "NEW ROUND from the lead: read .xagent/$taskName, which contains the other council members' positions and/or follow-up questions you have not seen yet.$targetNote " +
    'Respond to their strongest arguments; concede where they are right, hold firm where they are not. ' + $councilContract
} elseif ($readOnly) {
    "You are one member of a design council of independent AI models from different vendors, advising a lead engineer. The question is in .xagent/$taskName - read it.$targetNote " + $councilContract
} elseif ($Resume) {
    "FOLLOW-UP from the lead reviewer: there are NEW instructions you have not seen yet in .xagent/$taskName.$targetNote " +
    'Read that file now and apply the requested changes to the current files. ' + $contract
} else {
    "You are a sub-agent working in this git worktree. Your task is in .xagent/$taskName - read it and complete it.$targetNote " + $contract
}
if ($Agent -ceq 'agy' -and $readOnly) {
    # Plan mode denies shell commands; a model that reads files with the shell gets no output (V1, 2026-12-04).
    $prompt += ' Read files only with your file-reading tools: shell commands are denied in this mode.'
}

$logBase = Join-Path $runDir "$stamp-$suffix"
$stdoutF = "$logBase.stdout.json"; $stderrF = "$logBase.stderr.txt"; $pidF = "$logBase.pid"
Set-Content -LiteralPath "$logBase.prompt.txt" -Value ($prompt + "`n`n--- $taskName ---`n" + (Get-Content -Raw -LiteralPath $TaskFile))

# ---------- build command ----------
switch ($Agent) {
    'cursor' {
        # Cursor arguments only. The unsandboxed path prefixes powershell.exe -File <launcher>.
        # The sandboxed path runs <R>:\<version>\node.exe <R>:\<version>\index.js with these.
        $cursorArgs = @('-p', '--trust', '--disable-auto-update', '--output-format', 'json', '--workspace', $wt, '--model', $Model)
        # review: ask mode (read-only Q&A; plan mode made composer narrate without reporting)
        # council: plan mode (read-only analysis). Neither gets --force.
        if ($isReview) { $cursorArgs += @('--mode', 'ask') } elseif ($readOnly) { $cursorArgs += @('--mode', 'plan') } else { $cursorArgs += '--force' }
        if ($Resume) { $cursorArgs += @('--resume', $Resume) }
        $cursorArgs += $prompt
        $env:CURSOR_INVOKED_AS = 'agent.cmd'
        if (-not $sandboxed) {
            $launcher = Join-Path $cursorRoot 'cursor-agent.ps1'
            if (-not (Test-Path $launcher)) { Fail "Cursor CLI not found at $launcher" }
            $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            $cliArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $launcher) + $cursorArgs
        }
    }
    'agy' {
        # D4: only these flags. The schema is copied beside the task file and named relative to the worktree.
        $schemaName = if ($isReview) {
            if ($Mode -eq 'brainstorm') { 'brainstorm.schema.json' } else { 'review.schema.json' }
        } else { 'council.schema.json' }
        Copy-Item -LiteralPath (Join-Path $skillDir $schemaName) -Destination (Join-Path $xDir $schemaName) -Force
        $cliArgs = @('-p', $prompt, '--output-format', 'json', '--json-schema', ".xagent/$schemaName", '--model', $Model, '--mode', 'plan')
        if ($Resume) { $cliArgs += @('--conversation', $Resume) }
    }
}

# ---------- worker environment: drop known secret variables (best effort; see design Risks) ----------
$secretPattern = '(_API_KEY|_TOKEN|_SECRET)$|^(AWS_|AZURE_|ANTHROPIC_|OPENAI_)|^(GH_TOKEN|GITHUB_TOKEN|SSH_AUTH_SOCK|GOOGLE_APPLICATION_CREDENTIALS|DATABASE_URL)$'
foreach ($name in @([Environment]::GetEnvironmentVariables().Keys)) {
    if ($name -match $secretPattern) { Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue }
}

# ---------- run with timeout ----------
$ruleFilesRemoved = @()
$run = $null
$slot = $null
$h = $null
$launchError = $null
$agyTokenCopy = $null
$sw = [Diagnostics.Stopwatch]::StartNew()
$timedOut = $false; $exitCode = -1
try {
    if ($readOnly -and -not $KeepRuleFiles) {
        $ruleFilesRemoved = @(Get-RuleFiles $wt)   # @(): a single file would otherwise come back as a string
        foreach ($rf in $ruleFilesRemoved) { Remove-Item -LiteralPath (Join-Path $wt $rf) -Force -ErrorAction SilentlyContinue }
    }
    if ($sandboxed) {
        $slot = Get-SandboxSlot -TimeoutSec 60
        $wtName = [IO.Path]::GetFileName(((Get-Content -Raw -LiteralPath (Join-Path $wt '.git')) -replace '^gitdir:\s*', '').Trim())
        $runArgs = @{
            Slot     = $slot
            Repo     = $Repo
            Worktree = $wt
            WtName   = $wtName
            ReadOnly = $readOnly
            Agent    = $Agent
        }
        if ($Agent -ceq 'cursor') { $runArgs.Runtime = $runtime }
        if ($null -ne $envLinks) {
            $runArgs.EnvPaths = $envLinks.envPaths
            $runArgs.ExtraEnv = $envLinks.extraEnv
            $runArgs.PathSuffix = $envLinks.pathSuffix
        }
        if ($Agent -ceq 'agy') {
            # File-only token storage (see Start-DelegateAgyProcess).
            $agyEnv = @{}
            if ($runArgs.ContainsKey('ExtraEnv') -and $null -ne $runArgs.ExtraEnv) { foreach ($k in @($runArgs.ExtraEnv.Keys)) { $agyEnv[$k] = $runArgs.ExtraEnv[$k] } }
            $agyEnv['AGY_CLI_FORCE_FILE_TOKEN_STORAGE'] = '1'
            $runArgs.ExtraEnv = $agyEnv
        }
        $run = New-SandboxRun @runArgs
        if ($Agent -ceq 'cursor') {
            # The workspace is the slot letter, not the real path. With D:\... Cursor's permission check refused
            # every file write ("Blocked by permissions configuration") and its shell started in D:\..., where
            # PowerShell file commands walk the denied drive root. The slot letter maps the same worktree.
            $cursorArgs[[Array]::IndexOf($cursorArgs, '--workspace') + 1] = "$($run.slot):\"
            if ($Resume) {
                try {
                    $null = Move-SandboxChat -Worktree $wt -Slot $run.slot -SessionId $Resume
                } catch { $sandboxNotes += "could not move chat ${Resume} to slot $($run.slot): $($_.Exception.Message)" }
            }
            $sandboxExe = "$($run.runtimeLetter):\$($run.runtimeVersion)\node.exe"
            $sandboxArgs = [string[]](@("$($run.runtimeLetter):\$($run.runtimeVersion)\index.js") + $cursorArgs)
        } else {
            $sandboxExe = Get-AgyExePath
            $sandboxArgs = [string[]]$cliArgs
        }
        $h = Start-SandboxProcess -Run $run -Exe $sandboxExe -Arguments $sandboxArgs -StdoutPath $stdoutF -StderrPath $stderrF
        try {
            $me = Get-Process -Id $PID
            [ordered]@{
                pid = $PID; startTime = $me.StartTime.ToUniversalTime().ToString('o')
                childPid = $h.ProcessId; childStartTime = (Get-Process -Id $h.ProcessId).StartTime.ToUniversalTime().ToString('o')
                feature = $(if ($Feature) { $Feature } else { $null })
            } | ConvertTo-Json -Compress | Set-Content -LiteralPath $pidF
        } catch { }
        $done = [XagentSandbox]::Wait($h, $TimeoutSec * 1000)
        if ($done) {
            $exitCode = [XagentSandbox]::Finish($h)
        } else {
            [XagentSandbox]::Kill($h)
            [XagentSandbox]::Finish($h) | Out-Null
            $timedOut = $true
            $exitCode = -1
        }
    } elseif ($Agent -ceq 'agy') {
        $agyHome = Join-Path $wt '.xagent\agy-home'
        $tokenSrc = Join-Path (Get-AgyLoginFolder) '.gemini\antigravity-cli\antigravity-oauth-token'
        $agyTokenCopy = Join-Path $agyHome '.gemini\antigravity-cli\antigravity-oauth-token'
        if (-not (Test-Path -LiteralPath $tokenSrc -PathType Leaf)) {
            throw 'agy: not signed in; run delegate.ps1 -AgyLogin'
        }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $agyTokenCopy) | Out-Null
        Copy-Item -LiteralPath $tokenSrc -Destination $agyTokenCopy -Force
        $agyRun = Start-DelegateAgyProcess -Worktree $wt -AgyHome $agyHome -Arguments $cliArgs `
            -StdoutPath $stdoutF -StderrPath $stderrF -TimeoutSec $TimeoutSec -PidPath $pidF -Feature $Feature
        $timedOut = [bool]$agyRun.timedOut
        $exitCode = [int]$agyRun.exitCode
    } else {
        $proc = Start-Process -FilePath $exe -ArgumentList (($cliArgs | ForEach-Object { Quote $_ }) -join ' ') `
            -WorkingDirectory $wt -RedirectStandardOutput $stdoutF -RedirectStandardError $stderrF -NoNewWindow -PassThru
        try {
            $me = Get-Process -Id $PID
            [ordered]@{
                pid = $PID; startTime = $me.StartTime.ToUniversalTime().ToString('o')
                childPid = $proc.Id; childStartTime = $proc.StartTime.ToUniversalTime().ToString('o')
                feature = $(if ($Feature) { $Feature } else { $null })
            } | ConvertTo-Json -Compress | Set-Content -LiteralPath $pidF
        } catch { }
        $timedOut = -not $proc.WaitForExit($TimeoutSec * 1000)
        if ($timedOut) { try { $proc.Kill($true) } catch {}; $proc.WaitForExit(10000) | Out-Null }
        $exitCode = if ($timedOut) { -1 } else { $proc.ExitCode }
    }
} catch {
    $launchError = $_.Exception.Message
} finally {
    $sw.Stop()
    if ($agyTokenCopy) {
        Remove-Item -LiteralPath $agyTokenCopy -Force -ErrorAction SilentlyContinue
    }
    if ($null -ne $slot) {
        try {
            $sandboxNotes += @(Stop-SandboxRun -Run $run -Slot $slot -Handle $h)
        } catch {
            $sandboxNotes += @("stop failed: $($_.Exception.Message)")
        }
    }
    Remove-Item -LiteralPath $pidF -Force -ErrorAction SilentlyContinue
    if (@($ruleFilesRemoved).Count -gt 0) { Restore-RuleFiles $wt }
}
if ($launchError) { Fail $launchError }

$sandboxInfo = $null
if ($sandboxed -and $null -ne $run) {
    $sandboxInfo = [ordered]@{
        container      = $run.container
        slot           = $run.slot
        runtimeLetter  = $run.runtimeLetter
        runtimeVersion = $run.runtimeVersion
        patched        = [bool]$run.patched
    }
}
if ($null -ne $envLinks) {
    foreach ($envNote in @($envLinks.notes)) {
        if ($null -ne $envNote) { $sandboxNotes += [string]$envNote }
    }
}

$flatNotes = New-Object System.Collections.Generic.List[string]
foreach ($note in @($sandboxNotes)) {
    if ($null -eq $note) { continue }
    if ($note -is [System.Array]) {
        foreach ($inner in @($note)) {
            if ($null -ne $inner) { $flatNotes.Add([string]$inner) }
        }
    } else {
        $flatNotes.Add([string]$note)
    }
}
$sandboxNotes = $flatNotes.ToArray()

# ---------- parse output ----------
$raw = if (Test-Path $stdoutF) { Get-Content -Raw -LiteralPath $stdoutF } else { '' }
$j = $null; $sessionId = $null; $finalText = $null; $cliStatus = $null
if ($raw) {
    $line = ($raw -split "`r?`n" | Where-Object { $_.Trim().StartsWith('{') } | Select-Object -Last 1)
    try {
        $j = $line | ConvertFrom-Json
        if ($Agent -eq 'cursor') { $sessionId = $j.session_id; $finalText = $j.result; $cliStatus = $j.subtype }
        else { $sessionId = $j.conversation_id; $finalText = $j.response; $cliStatus = $j.status }
    } catch { $finalText = $raw }
}

$result = $null
if ($Agent -eq 'agy' -and $j -and $j.PSObject.Properties['structured_output'] -and $j.structured_output) { $result = $j.structured_output }
if (-not $result -and (Test-Path $resultFile)) { try { $result = Get-Content -Raw -LiteralPath $resultFile | ConvertFrom-Json } catch { } }
if (-not $result -and $finalText) {
    # models sometimes add a preamble or code fences; try the outermost {...} span
    $t = ($finalText -replace '(?s)^\s*```(json)?\s*', '' -replace '(?s)\s*```\s*$', '')
    try { $result = $t | ConvertFrom-Json } catch {
        $i = $finalText.IndexOf('{'); $k = $finalText.LastIndexOf('}')
        if ($i -ge 0 -and $k -gt $i) { try { $result = $finalText.Substring($i, $k - $i + 1) | ConvertFrom-Json } catch { } }
    }
}

$changes = @(& git -C $wt status --porcelain --untracked-files=all 2>$null | Where-Object {
    $_ -notmatch '\.xagent/' -and ($_ -replace '^.. ', '') -notmatch '(^|/)\.venv/?$'
})
$diffStat = (& git -C $wt diff --shortstat 2>$null) -join ' '
$stderrTail = if (Test-Path $stderrF) {
    ((Get-Content -LiteralPath $stderrF | Where-Object { $_ -notmatch 'logging before google.Init' }) | Select-Object -Last 5) -join "`n"
} else { '' }

# ---------- normalized token usage + central run log (outside every repo) ----------
function N($o, [string[]]$names) { foreach ($n in $names) { if ($o -and $o.PSObject.Properties[$n]) { return [int64]$o.$n } }; return 0 }
$u = if ($j -and $j.PSObject.Properties['usage']) { $j.usage } else { $null }
$usage = [ordered]@{
    input      = N $u 'inputTokens', 'input_tokens'
    output     = N $u 'outputTokens', 'output_tokens'
    reasoning  = N $u 'reasoningTokens', 'thinking_tokens'
    cacheRead  = N $u 'cacheReadTokens', 'cache_read_tokens'
    cacheWrite = N $u 'cacheWriteTokens', 'cache_write_tokens'
}
$usage.total = $usage.input + $usage.output + $usage.reasoning   # Cursor's own figure also adds cacheRead
try {
    $logDir = if ($env:XAGENT_LOG_DIR) { $env:XAGENT_LOG_DIR } else { Join-Path $env:LOCALAPPDATA 'xagent' }
    New-Item -ItemType Directory -Force $logDir | Out-Null
    $rec = [ordered]@{ ts = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss'); repo = $Repo; taskId = $TaskId; agent = $Agent; profile = $Profile; model = $Model; role = $(if ($roleName) { $roleName } else { $null }) }
    if ($Seat) { $rec.seat = $Seat }
    if ($Feature) { $rec.feature = $Feature }
    $rec.resumed = [bool]$Resume; $rec.seconds = [int]$sw.Elapsed.TotalSeconds; $rec.exitCode = $exitCode; $rec.timedOut = $timedOut; $rec.usage = $usage
    $rec.sandboxed = [bool]$sandboxed
    $rec.sandbox = $sandboxInfo
    $rec.skillDir = $skillDir
    $rec.sandboxNotes = @($sandboxNotes)
    Add-Content -LiteralPath (Join-Path $logDir 'runs.jsonl') -Value ($rec | ConvertTo-Json -Compress -Depth 4)
} catch { }

$isBrainstorm = ($isReview -and $Mode -eq 'brainstorm')
$brainstormReportText = $null
if ($isBrainstorm) {
    if ($result -and $result.PSObject.Properties['report']) { $brainstormReportText = [string]$result.report }
    else { $brainstormReportText = [string]$finalText }
}

$reviewFile = $null
if ($isBrainstorm) {
    if (-not [string]::IsNullOrWhiteSpace($brainstormReportText)) {
        $reviewFile = "$logBase.review.md"
        Set-Content -LiteralPath $reviewFile -Value "<!-- persona: $Persona | agent: $Agent | model: $Model -->`n$brainstormReportText"
    }
} elseif ($isReview -and ($finalText -or $result)) {
    # full report goes to a file: read it in sections (headroom compresses long tool output)
    $reviewFile = "$logBase.review.md"
    $body = $finalText
    if ($result -and $result.PSObject.Properties['findings']) {
        $md = @()
        if ($result.PSObject.Properties['paraphrase'] -and $result.paraphrase) { $md += "## Paraphrase`n`n$($result.paraphrase)`n" }
        $md += "## Verdict: $($result.verdict)`n"
        foreach ($f in $result.findings) {
            $md += "### [$($f.severity)] $($f.scope)`n`n$($f.description)"
            if ($f.PSObject.Properties['recommendation'] -and $f.recommendation) { $md += "`n**Recommendation:** $($f.recommendation)" }
            $md += ''
        }
        $body = $md -join "`n"
    }
    Set-Content -LiteralPath $reviewFile -Value "<!-- persona: $Persona | agent: $Agent | model: $Model -->`n$body"
}

$violation = $null
if ($readOnly) {
    $tracked = @(& git -C $wt status --porcelain --untracked-files=no 2>$null)
    if ($tracked.Count -gt 0) { $violation = "read-only run modified tracked files: $($tracked -join '; ')" }
}

$agyQuotaStopError = $null
if ($Agent -ceq 'agy' -and ($timedOut -or ($exitCode -ne 0) -or ($cliStatus -cne 'SUCCESS'))) {
    $loginFolder = Get-AgyLoginFolder
    $usageAfterFail = Get-AgyUsage -LoginFolder $loginFolder -RetryDelaySec (Get-DelegateAgyRetrySec)
    $quotaAfterFail = Test-AgyQuotaFloor -Usage $usageAfterFail `
        -FiveHourFloor (Get-DelegateAgyFloor -Config $cfg -Name 'fiveHourFloorPercent') `
        -WeeklyFloor (Get-DelegateAgyFloor -Config $cfg -Name 'weeklyFloorPercent')
    if ($quotaAfterFail -and ($quotaAfterFail.StartsWith('quota: five-hour ') -or $quotaAfterFail.StartsWith('quota: weekly '))) {
        $stopText = $quotaAfterFail.Substring(7)
        $agyQuotaStopError = "quota stop: $stopText"
        $fallbacks += [ordered]@{ agent = 'agy'; model = $Model; reason = $agyQuotaStopError }
    } elseif ($quotaAfterFail -and $quotaAfterFail.StartsWith('quota: unknown')) {
        $sandboxNotes += "agy usage after failure: $($quotaAfterFail.Substring(7))"
    }
}

# agy can end with status SUCCESS and an empty response when plan mode denied a tool it needed.
$agyNoOutputError = $null
if ($Agent -ceq 'agy' -and -not $timedOut -and $exitCode -eq 0 -and $cliStatus -ceq 'SUCCESS' -and -not $result -and [string]::IsNullOrWhiteSpace([string]$finalText)) {
    $denied = @()
    if ($j -and $j.PSObject.Properties['denied_actions'] -and $j.denied_actions) { $denied = @($j.denied_actions | ForEach-Object { [string]$_.action }) }
    $agyNoOutputError = if ($denied.Count -gt 0) { "agy: no output (denied: $($denied -join ', '))" } else { 'agy: no output' }
}
$brainstormEmptyError = $null
if ($isBrainstorm -and -not $timedOut -and $exitCode -eq 0 -and -not $violation -and [string]::IsNullOrWhiteSpace($brainstormReportText)) {
    $brainstormEmptyError = 'brainstorm: empty report'
}
$runOk = if ($Agent -ceq 'agy') {
    (-not $timedOut -and $exitCode -eq 0 -and -not $violation -and $cliStatus -ceq 'SUCCESS' -and -not $agyNoOutputError -and -not $brainstormEmptyError)
} else {
    (-not $timedOut -and $exitCode -eq 0 -and -not $violation -and -not $brainstormEmptyError)
}

$summaryOut = @{
    ok          = $runOk
    violation   = $violation
    profile     = $Profile
    role        = $(if ($roleName) { $roleName } else { $null })
    candidate   = $candidateIndex
    fallbacks   = @($fallbacks)
    model       = $Model
    usage       = $usage
    agent       = $Agent
    seat        = $(if ($Seat) { $Seat } else { $null })
    feature     = $(if ($Feature) { $Feature } else { $null })
    taskId      = $TaskId
    worktree    = $wt
    branch      = $branch
    baseSha     = $baseSha
    exitCode    = $exitCode
    timedOut    = $timedOut
    seconds     = [int]$sw.Elapsed.TotalSeconds
    cliStatus   = $cliStatus
    sessionId   = $sessionId
    result      = $(if ($isReview) { $null } elseif ($result) { $result } elseif ($finalText) { $finalText.Substring(0, [Math]::Min(1500, $finalText.Length)) } else { $null })
    reviewFile  = $reviewFile
    changes     = $changes
    diffStat    = $diffStat
    stderrTail   = $stderrTail
    logs         = $logBase
    sandboxed    = [bool]$sandboxed
    sandbox      = $sandboxInfo
    skillDir     = $skillDir
    sandboxNotes = @($sandboxNotes)
}
if ($agyQuotaStopError) { $summaryOut['error'] = $agyQuotaStopError }
elseif ($agyNoOutputError) { $summaryOut['error'] = $agyNoOutputError }
elseif ($brainstormEmptyError) { $summaryOut['error'] = $brainstormEmptyError }
if ($waitingForAgySec -gt 0) { $summaryOut['waitingForAgySec'] = [int]$waitingForAgySec }
if ($isReview) { $summaryOut['mode'] = $Mode }
Out-Summary $summaryOut
} finally {
    if ($agyMutexHeld -and $null -ne $agyMutex) {
        try { $agyMutex.ReleaseMutex() } catch { }
        $agyMutexHeld = $false
    }
    if ($null -ne $agyMutex) {
        try { $agyMutex.Dispose() } catch { }
        $agyMutex = $null
    }
}
