# Fake agy for delegate launch tests. Logs every argv line, answers usage/models from files, and prints a scripted -p result.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$log = $env:FAKE_AGY_LOG
if (-not [string]::IsNullOrWhiteSpace($log)) {
    $argvJson = ConvertTo-Json -Compress -InputObject @($args)
    Add-Content -LiteralPath $log -Value $argvJson -Encoding utf8
    $userProfile = [string]$env:USERPROFILE
    $tokenExists = $false
    if (-not [string]::IsNullOrWhiteSpace($userProfile)) {
        $tokenPath = Join-Path $userProfile '.gemini\antigravity-cli\antigravity-oauth-token'
        $tokenExists = Test-Path -LiteralPath $tokenPath -PathType Leaf
    }
    $encodedProfile = ConvertTo-Json -Compress -InputObject $userProfile
    $tokenJson = if ($tokenExists) { 'true' } else { 'false' }
    Add-Content -LiteralPath ($log + '.env') -Value ('{"token":' + $tokenJson + ',"userprofile":' + $encodedProfile + ',"filestore":' + (ConvertTo-Json -Compress -InputObject ([string]$env:AGY_CLI_FORCE_FILE_TOKEN_STORAGE)) + '}') -Encoding utf8
}

function Write-FakeAgyFile([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    [Console]::Out.Write([IO.File]::ReadAllText($Path))
}

$command = ''
if (@($args).Count -gt 0) { $command = [string]$args[0] }

if ($command -ceq 'usage') {
    Write-FakeAgyFile ([string]$env:FAKE_AGY_USAGE_FILE)
    exit 0
}
if ($command -ceq 'models') {
    Write-FakeAgyFile ([string]$env:FAKE_AGY_MODELS_FILE)
    exit 0
}
if ($command -ceq '-p') {
    $afterUsage = [string]$env:FAKE_AGY_USAGE_AFTER_FILE
    $usagePath = [string]$env:FAKE_AGY_USAGE_FILE
    if (-not [string]::IsNullOrWhiteSpace($afterUsage) -and -not [string]::IsNullOrWhiteSpace($usagePath) -and (Test-Path -LiteralPath $afterUsage -PathType Leaf)) {
        Copy-Item -LiteralPath $afterUsage -Destination $usagePath -Force
    }
    if ([string]$env:FAKE_AGY_RESULT -ceq 'fail') {
        [Console]::Out.WriteLine('{"conversation_id":"fake-conv-2","status":"FAILURE","response":"failed"}')
        exit 1
    }
    if ([string]$env:FAKE_AGY_RESULT -ceq 'denied-empty') {
        [Console]::Out.WriteLine('{"conversation_id":"fake-conv-4","status":"SUCCESS","response":"","denied_actions":[{"action":"command","display_name":"Bash"}]}')
        exit 0
    }
    if ([string]$env:FAKE_AGY_RESULT -ceq 'error-status') {
        [Console]::Out.WriteLine('{"conversation_id":"fake-conv-3","status":"ERROR","response":"error"}')
        exit 0
    }
    if ([string]$env:FAKE_AGY_RESULT -ceq 'empty-report') {
        [Console]::Out.WriteLine('{"conversation_id":"fake","status":"SUCCESS","response":"","structured_output":{"report":"  "}}')
        exit 0
    }
    $brainstormSchema = $false
    for ($ai = 0; $ai -lt @($args).Count; $ai++) {
        if ([string]$args[$ai] -ceq '--json-schema' -and ($ai + 1) -lt @($args).Count -and [string]$args[$ai + 1] -like '*brainstorm.schema.json') {
            $brainstormSchema = $true
            break
        }
    }
    if ($brainstormSchema) {
        [Console]::Out.WriteLine('{"conversation_id":"fake-conv-1","status":"SUCCESS","response":"ok","structured_output":{"report":"## Fake brainstorm report"},"duration_seconds":1,"num_turns":1,"usage":{"input_tokens":100,"output_tokens":20,"thinking_tokens":5,"cache_read_tokens":7,"total_tokens":125}}')
        exit 0
    }
    [Console]::Out.WriteLine('{"conversation_id":"fake-conv-1","status":"SUCCESS","response":"ok","structured_output":{"findings":[],"verdict":"ready"},"duration_seconds":1,"num_turns":1,"usage":{"input_tokens":100,"output_tokens":20,"thinking_tokens":5,"cache_read_tokens":7,"total_tokens":125}}')
    exit 0
}
if ($command -ceq 'acp' -and @($args).Count -gt 1 -and [string]$args[1] -ceq '--login') {
    [Console]::Out.WriteLine('Open this link: https://example.test/auth?state=fake')
    [Console]::Out.Flush()
    $stdinLine = [Console]::In.ReadLine()
    if ($stdinLine -ceq [string]$env:FAKE_AGY_LOGIN_CODE) {
        $tokenPath = Join-Path ([string]$env:USERPROFILE) '.gemini\antigravity-cli\antigravity-oauth-token'
        $tokenDir = Split-Path -Parent $tokenPath
        if (-not (Test-Path -LiteralPath $tokenDir)) {
            New-Item -ItemType Directory -Force -Path $tokenDir | Out-Null
        }
        [IO.File]::WriteAllText($tokenPath, 'fake-oauth-token', [Text.UTF8Encoding]::new($false))
        exit 0
    }
    [Console]::Out.WriteLine('error: invalid_grant')
    exit 1
}
exit 0
