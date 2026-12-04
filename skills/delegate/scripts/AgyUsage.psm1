#Requires -Version 7.0
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-AgyExePath {
    if (-not [string]::IsNullOrWhiteSpace($env:XAGENT_AGY_ROOT)) {
        return (Join-Path $env:XAGENT_AGY_ROOT 'agy.exe')
    }
    $local = [Environment]::GetFolderPath('LocalApplicationData')
    return Join-Path (Join-Path $local 'agy\bin') 'agy.exe'
}

function Get-AgyLoginFolder {
    $folder = if (-not [string]::IsNullOrWhiteSpace($env:XAGENT_AGY_LOGIN)) {
        $env:XAGENT_AGY_LOGIN
    } else {
        $local = [Environment]::GetFolderPath('LocalApplicationData')
        Join-Path $local 'xagent\agy-login'
    }
    return [IO.Path]::GetFullPath($folder).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
}

function Invoke-AgyHostCommand {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$LoginFolder,
        [Parameter(Mandatory)][string[]]$Arguments
    )

    $login = [IO.Path]::GetFullPath($LoginFolder).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $exe = Get-AgyExePath

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true

    foreach ($arg in @($Arguments)) { $null = $psi.ArgumentList.Add([string]$arg) }

    $appData = Join-Path $login 'AppData\Roaming'
    $localAppData = Join-Path $login 'AppData\Local'
    foreach ($key in @($psi.Environment.Keys)) { [void]$psi.Environment.Remove($key) }
    foreach ($entry in [Environment]::GetEnvironmentVariables('Process').GetEnumerator()) {
        $psi.Environment[$entry.Key] = [string]$entry.Value
    }
    $psi.Environment['USERPROFILE'] = $login
    $psi.Environment['HOME'] = $login
    $psi.Environment['APPDATA'] = $appData
    $psi.Environment['LOCALAPPDATA'] = $localAppData
    # agy keeps its token in the Windows Credential Manager when it can, and deletes the token file after a host refresh. Force the file.
    $psi.Environment['AGY_CLI_FORCE_FILE_TOKEN_STORAGE'] = '1'

    $proc = [Diagnostics.Process]::Start($psi)
    try {
        # Read both streams while the process runs, so a full pipe cannot block it.
        $outTask = $proc.StandardOutput.ReadToEndAsync()
        $errTask = $proc.StandardError.ReadToEndAsync()
        if (-not $proc.WaitForExit(60000)) {
            try { $proc.Kill($true) } catch { }
            return @{ exitCode = -1; stdout = ''; stderr = 'agy: timed out' }
        }
        $proc.WaitForExit()
        return @{ exitCode = $proc.ExitCode; stdout = $outTask.GetAwaiter().GetResult(); stderr = $errTask.GetAwaiter().GetResult() }
    } finally {
        $proc.Dispose()
    }
}

function ConvertFrom-AgyUsageGeminiLine {
    param(
        [string[]]$Fields,
        [string]$Kind
    )

    if (@($Fields).Count -lt 4) { return @{ ok = $false; reason = "malformed $Kind line" } }
    if ($Fields[0] -cne 'Gemini Models') { return @{ ok = $false; reason = "malformed $Kind line" } }
    $limitLabel = if ($Kind -ceq 'weekly') { 'Weekly Limit Remaining' } else { 'Five Hour Limit Remaining' }
    if ($Fields[1] -cne $limitLabel) { return @{ ok = $false; reason = "malformed $Kind line" } }
    if ($Fields[2] -notmatch '^(\d{1,3})%$') { return @{ ok = $false; reason = "malformed $Kind percent" } }
    $pct = [int]$Matches[1]
    if ($pct -gt 100) { return @{ ok = $false; reason = "malformed $Kind percent" } }
    try {
        $reset = [DateTimeOffset]::Parse($Fields[3], [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal)
    } catch {
        return @{ ok = $false; reason = "malformed $Kind reset time" }
    }
    return @{ ok = $true; percent = $pct; reset = $reset }
}

function ConvertFrom-AgyUsageText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Text
    )

    $weekly = $null
    $fiveHour = $null
    foreach ($line in @($Text -split "`r?`n")) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $fields = [string[]]($line.Split([char]9, [StringSplitOptions]::None))
        if ($fields.Count -lt 2 -or $fields[0] -cne 'Gemini Models') { continue }
        if ($fields[1] -ceq 'Weekly Limit Remaining') {
            $parsed = ConvertFrom-AgyUsageGeminiLine -Fields $fields -Kind 'weekly'
            if (-not $parsed.ok) { return [ordered]@{ error = $parsed.reason } }
            $weekly = $parsed
        } elseif ($fields[1] -ceq 'Five Hour Limit Remaining') {
            $parsed = ConvertFrom-AgyUsageGeminiLine -Fields $fields -Kind 'five-hour'
            if (-not $parsed.ok) { return [ordered]@{ error = $parsed.reason } }
            $fiveHour = $parsed
        }
    }

    if ($null -eq $weekly -or $null -eq $fiveHour) {
        return [ordered]@{ error = 'missing Gemini Models usage line' }
    }

    return [ordered]@{
        fiveHourPercent = $fiveHour.percent
        weeklyPercent   = $weekly.percent
        fiveHourReset   = $fiveHour.reset
        weeklyReset     = $weekly.reset
    }
}

function Get-AgyUsage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$LoginFolder,
        [double]$RetryDelaySec = 5
    )

    $attempt = Invoke-AgyHostCommand -LoginFolder $LoginFolder -Arguments @('usage')
    $parsed = $null
    if ($attempt.exitCode -eq 0) {
        $parsed = ConvertFrom-AgyUsageText -Text $attempt.stdout
        if (-not $parsed.Contains('error')) { return $parsed }
    }

    if ($RetryDelaySec -gt 0) { Start-Sleep -Seconds $RetryDelaySec }
    $retry = Invoke-AgyHostCommand -LoginFolder $LoginFolder -Arguments @('usage')
    if ($retry.exitCode -ne 0) {
        $msg = if ([string]::IsNullOrWhiteSpace($retry.stderr)) { 'agy usage failed' } else { $retry.stderr.Trim() }
        return [ordered]@{ error = $msg }
    }
    $parsedRetry = ConvertFrom-AgyUsageText -Text $retry.stdout
    if ($parsedRetry.Contains('error')) { return $parsedRetry }
    return $parsedRetry
}

function Test-AgyQuotaFloor {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Usage,
        [Parameter(Mandatory)][int]$FiveHourFloor,
        [Parameter(Mandatory)][int]$WeeklyFloor
    )

    if ($Usage -is [System.Collections.IDictionary] -and $Usage.Contains('error')) {
        $err = [string]$Usage['error']
        return "quota: unknown ($err)"
    }

    $five = $Usage.fiveHourPercent
    $weekly = $Usage.weeklyPercent
    if ($five -le $FiveHourFloor) { return "quota: five-hour $five%" }
    if ($weekly -le $WeeklyFloor) { return "quota: weekly $weekly%" }
    return $null
}

function ConvertFrom-AgyModelsText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Text
    )

    $ids = [System.Collections.Generic.List[string]]::new()
    foreach ($line in @($Text -split "`r?`n")) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        if ($line -ceq 'Fetching available models...') { continue }
        $tab = $line.IndexOf("`t")
        if ($tab -lt 1) { return [ordered]@{ error = 'malformed models line' } }
        $id = $line.Substring(0, $tab).Trim()
        if ([string]::IsNullOrWhiteSpace($id)) { return [ordered]@{ error = 'malformed models line' } }
        $ids.Add($id)
    }
    if ($ids.Count -eq 0) { return [ordered]@{ error = 'no models' } }
    return $ids.ToArray()
}

function Get-AgyModels {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$LoginFolder
    )

    $attempt = Invoke-AgyHostCommand -LoginFolder $LoginFolder -Arguments @('models')
    if ($attempt.exitCode -ne 0) {
        $msg = if ([string]::IsNullOrWhiteSpace($attempt.stderr)) { 'agy models failed' } else { $attempt.stderr.Trim() }
        return [ordered]@{ error = $msg }
    }
    return ConvertFrom-AgyModelsText -Text $attempt.stdout
}

Export-ModuleMember -Function Get-AgyExePath, Get-AgyLoginFolder, ConvertFrom-AgyUsageText, Get-AgyUsage, Test-AgyQuotaFloor, ConvertFrom-AgyModelsText, Get-AgyModels