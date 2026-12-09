#Requires -Modules @{ModuleName='Pester';ModuleVersion='5.5'}

$script:ExpectedVerdict = @{
    'review-clean-text.md'           = 'clean'
    'review-findings-text.md'        = 'findings'
    'review-feature.md'              = 'feature'
    'review-ready-schema.md'         = 'clean'
    'review-not-ready-schema.md'     = 'findings'
    'review-feature-schema.md'       = 'feature'
    'review-feature-bad-criterion.md' = 'findings'
    'review-both-forms.md'           = 'findings'
}

$script:FeaturePattern = '^\s*REALLY-A-FEATURE:\s*(interface|size|trade-off|guard)\b'
$script:SchemaPattern = '^## Verdict:\s*(ready|ready-with-fixes|not-ready)\s*$'
$script:TextPattern = '^VERDICT:\s*(clean|findings)\s*$'
$script:MalformedFeaturePattern = '^\s*REALLY-A-FEATURE:'

BeforeDiscovery {
    $script:ExpectedVerdict = @{
        'review-clean-text.md'           = 'clean'
        'review-findings-text.md'        = 'findings'
        'review-feature.md'              = 'feature'
        'review-ready-schema.md'         = 'clean'
        'review-not-ready-schema.md'     = 'findings'
        'review-feature-schema.md'       = 'feature'
        'review-feature-bad-criterion.md' = 'findings'
        'review-both-forms.md'           = 'findings'
    }
}

BeforeAll {
    . (Join-Path $PSScriptRoot '../../feature/tests/TestHelpers.ps1')
    $script:TextPattern = '^VERDICT:\s*(clean|findings)\s*$'
    $script:SchemaPattern = '^## Verdict:\s*(ready|ready-with-fixes|not-ready)\s*$'
    $script:FeaturePattern = '^\s*REALLY-A-FEATURE:\s*(interface|size|trade-off|guard)\b'
    $script:MalformedFeaturePattern = '^\s*REALLY-A-FEATURE:'
    $script:ExpectedVerdict = @{
        'review-clean-text.md'            = 'clean'
        'review-findings-text.md'         = 'findings'
        'review-feature.md'               = 'feature'
        'review-ready-schema.md'          = 'clean'
        'review-not-ready-schema.md'      = 'findings'
        'review-feature-schema.md'        = 'feature'
        'review-feature-bad-criterion.md' = 'findings'
        'review-both-forms.md'            = 'findings'
    }
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:CycleSchema = Join-Path $script:RepoRoot 'skills/light-cycle/schemas/cycle.schema.json'
    $script:FilesSchema = Join-Path $script:RepoRoot 'skills/light-cycle/schemas/files.schema.json'
    $script:FixturesDir = Join-Path $script:RepoRoot 'skills/light-cycle/tests/fixtures'

    function script:Test-CycleJson {
        param($Object)
        $json = $Object | ConvertTo-Json -Depth 10
        Test-Json -Json $json -SchemaFile $script:CycleSchema -ErrorAction SilentlyContinue
    }

    function script:Test-FilesJson {
        param($Object)
        $json = $Object | ConvertTo-Json -Depth 10
        Test-Json -Json $json -SchemaFile $script:FilesSchema -ErrorAction SilentlyContinue
    }

    $script:Ts = '2026-12-09T22:00:00Z'
    $script:Hex40 = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    $script:Hex64 = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'

    function script:New-CycleBase {
        return @{
            name           = 'status-last-task'
            branch         = 'fix/status-last-task'
            baseSha        = $null
            phase          = 'checklist'
            title          = $null
            workerWorktree = $null
            stop           = $null
            approved       = $null
            counters       = @{
                checklistReviews = 0
                workerRuns       = 0
                diffReviews      = 0
                tests            = 0
            }
            runs           = @()
            tests          = @()
        }
    }

    function script:SearchReviewLinesForD5 {
        param(
            [string[]]$FileLines,
            [string]$PatternText,
            [int]$GroupNum = -1
        )
        $hits = [System.Collections.Generic.List[object]]::new()
        for ($i = 0; $i -lt $FileLines.Count; $i++) {
            $m = [regex]::Match($FileLines[$i], $PatternText)
            if ($m.Success) {
                $cap = if ($GroupNum -ge 0) { $m.Groups[$GroupNum].Value } else { $null }
                $hits.Add([pscustomobject]@{ Index = $i; Captured = $cap })
            }
        }
        return $hits
    }
}

Describe 'light-cycle schemas' {
    It 'valid fresh checklist cycle.json passes schema' {
        $obj = New-CycleBase
        Test-CycleJson $obj | Should -BeTrue
    }

    It 'valid executing cycle with approved and runs passes schema' {
        $obj = New-CycleBase
        $obj.phase = 'executing'
        $obj.baseSha = $script:Hex40
        $obj.title = 'Status last task'
        $obj.workerWorktree = 'C:/placeholder/worktree'
        $obj.approved = @{
            checklistHash = $script:Hex64
            filesHash     = $script:Hex64
            quote         = 'yes'
            at            = $script:Ts
        }
        $obj.counters = @{
            checklistReviews = 1
            workerRuns       = 1
            diffReviews      = 0
            tests            = 0
        }
        $obj.runs = @(
            @{
                step          = 'checklist-review'
                runId         = 'lc-status-last-task-c1'
                ok            = $true
                error         = $null
                agent         = 'cursor'
                model         = 'composer-2.5'
                family        = 'composer'
                commit        = $script:Hex40
                verdict       = 'clean'
                checklistHash = $script:Hex64
                filesHash     = $null
                at            = $script:Ts
            },
            @{
                step          = 'worker'
                runId         = 'lc-status-last-task-w'
                ok            = $true
                error         = $null
                agent         = 'cursor'
                model         = 'composer-2.5'
                family        = 'composer'
                commit        = $script:Hex40
                verdict       = $null
                checklistHash = $null
                filesHash     = $null
                at            = $script:Ts
            }
        )
        Test-CycleJson $obj | Should -BeTrue
    }

    It 'valid executing cycle with real baseSha and failed worker run passes schema' {
        $obj = New-CycleBase
        $obj.phase = 'executing'
        $obj.baseSha = '0123456789abcdef0123456789abcdef01234567'
        $obj.runs = @(
            @{
                step          = 'worker'
                runId         = 'lc-status-last-task-w2'
                ok            = $false
                error         = 'worker failed'
                agent         = 'cursor'
                model         = $null
                family        = $null
                commit        = $null
                verdict       = $null
                checklistHash = $null
                filesHash     = $null
                at            = $script:Ts
            }
        )
        Test-CycleJson $obj | Should -BeTrue
    }

    It 'valid stopped rebuilt cycle record passes schema' {
        $obj = New-CycleBase
        $obj.phase = 'stopped'
        $obj.baseSha = $script:Hex40
        $obj.title = $null
        $obj.workerWorktree = 'C:/placeholder/worktree'
        $obj.stop = @{
            reason = 'corrupt cycle.json'
            at     = $script:Ts
        }
        $obj.approved = $null
        $obj.runs = @()
        $obj.tests = @()
        Test-CycleJson $obj | Should -BeTrue
    }

    It 'cycle.json with extra top-level property fails schema' {
        $obj = New-CycleBase
        $obj | Add-Member -NotePropertyName extra -NotePropertyValue 1
        Test-CycleJson $obj | Should -BeFalse
    }

    It 'cycle.json with invalid phase fails schema' {
        $obj = New-CycleBase
        $obj.phase = 'reviewing'
        Test-CycleJson $obj | Should -BeFalse
    }

    It 'cycle.json with invalid run step fails schema' {
        $obj = New-CycleBase
        $obj.runs = @(
            @{
                step          = 'review'
                runId         = 'lc-x'
                ok            = $true
                error         = $null
                agent         = 'cursor'
                model         = 'm'
                family        = 'f'
                commit        = $script:Hex40
                verdict       = 'clean'
                checklistHash = $null
                filesHash     = $null
                at            = $script:Ts
            }
        )
        Test-CycleJson $obj | Should -BeFalse
    }

    It 'cycle.json with invalid verdict fails schema' {
        $obj = New-CycleBase
        $obj.runs = @(
            @{
                step          = 'checklist-review'
                runId         = 'lc-x'
                ok            = $true
                error         = $null
                agent         = 'cursor'
                model         = 'm'
                family        = 'f'
                commit        = $script:Hex40
                verdict       = 'maybe'
                checklistHash = $null
                filesHash     = $null
                at            = $script:Ts
            }
        )
        Test-CycleJson $obj | Should -BeFalse
    }

    It 'cycle.json with 39-hex commit fails schema' {
        $obj = New-CycleBase
        $obj.tests = @(
            @{
                commit   = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
                status   = 'ran'
                exitCode = 0
                at       = $script:Ts
            }
        )
        Test-CycleJson $obj | Should -BeFalse
    }

    It 'cycle.json with uppercase hash fails schema' {
        $obj = New-CycleBase
        $obj.approved = @{
            checklistHash = ('A' * 64)
            filesHash     = $script:Hex64
            quote         = 'yes'
            at            = $script:Ts
        }
        Test-CycleJson $obj | Should -BeFalse
    }

    It 'cycle.json with non-integer exitCode fails schema' {
        $obj = New-CycleBase
        $obj.tests = @(
            @{
                commit   = $script:Hex40
                status   = 'ran'
                exitCode = 1.5
                at       = $script:Ts
            }
        )
        Test-CycleJson $obj | Should -BeFalse
    }

    It 'cycle.json missing required property fails schema' {
        $obj = New-CycleBase
        $ht = [ordered]@{}
        foreach ($k in $obj.Keys) {
            if ($k -ne 'tests') { $ht[$k] = $obj[$k] }
        }
        Test-CycleJson ([hashtable]$ht) | Should -BeFalse
    }

    It 'valid files.json passes schema' {
        $obj = @{
            primary   = @('src/status.ps1', 'tests/status.Tests.ps1')
            test      = 'pwsh -NoProfile -File scripts/test.ps1 -Path tests'
            changelog = $true
        }
        Test-FilesJson $obj | Should -BeTrue
    }

    It 'files.json with changelog false passes schema' {
        $obj = @{
            primary   = @('a')
            test      = 'pwsh -c true'
            changelog = $false
        }
        Test-FilesJson $obj | Should -BeTrue
    }

    It 'files.json with one-character primary path passes schema' {
        $obj = @{
            primary   = @('a')
            test      = 'pwsh -c true'
            changelog = $true
        }
        Test-FilesJson $obj | Should -BeTrue
    }

    It 'files.json with glob in primary fails schema' {
        $obj = @{
            primary   = @('src/*.ps1')
            test      = 'pwsh -c true'
            changelog = $true
        }
        Test-FilesJson $obj | Should -BeFalse
    }

    It 'files.json with .. segment in primary fails schema' {
        $obj = @{
            primary   = @('src/../other/file.ps1')
            test      = 'pwsh -c true'
            changelog = $true
        }
        Test-FilesJson $obj | Should -BeFalse
    }

    It 'files.json with trailing slash in primary fails schema' {
        $obj = @{
            primary   = @('src/dir/')
            test      = 'pwsh -c true'
            changelog = $true
        }
        Test-FilesJson $obj | Should -BeFalse
    }

    It 'files.json with empty primary array fails schema' {
        $obj = @{
            primary   = @()
            test      = 'pwsh -c true'
            changelog = $true
        }
        Test-FilesJson $obj | Should -BeFalse
    }

    It 'files.json with empty test string fails schema' {
        $obj = @{
            primary   = @('a')
            test      = ''
            changelog = $true
        }
        Test-FilesJson $obj | Should -BeFalse
    }

    It 'files.json with non-boolean changelog fails schema' {
        $obj = @{
            primary   = @('a')
            test      = 'pwsh -c true'
            changelog = 'yes'
        }
        Test-FilesJson $obj | Should -BeFalse
    }

    It 'files.json missing changelog fails schema' {
        $ht = [ordered]@{
            primary = @('a')
            test    = 'pwsh -c true'
        }
        Test-FilesJson ([hashtable]$ht) | Should -BeFalse
    }

    It 'files.json with extra property fails schema' {
        $obj = @{
            primary   = @('a')
            test      = 'pwsh -c true'
            changelog = $true
            extra     = 1
        }
        Test-FilesJson $obj | Should -BeFalse
    }

    It 'review-clean-text.md matches D5 verdict patterns' {
        $fileLines = @(Get-Content -LiteralPath (Join-Path $script:FixturesDir 'review-clean-text.md'))
        $text = SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:TextPattern -GroupNum 1
        $text.Count | Should -BeGreaterThan 0
        ($text | Where-Object { $_.Captured -eq 'clean' }).Count | Should -BeGreaterThan 0
        (SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:FeaturePattern).Count | Should -Be 0
        (SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:SchemaPattern).Count | Should -Be 0
        $script:ExpectedVerdict['review-clean-text.md'] | Should -Be 'clean'
    }

    It 'review-findings-text.md decisive lines match D5 patterns' {
        $fileLines = @(Get-Content -LiteralPath (Join-Path $script:FixturesDir 'review-findings-text.md'))
        $text = SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:TextPattern -GroupNum 1
        $text.Count | Should -BeGreaterThan 0
        $text[-1].Captured | Should -Be 'findings'
        (SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:FeaturePattern).Count | Should -Be 0
        (SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:SchemaPattern).Count | Should -Be 0
    }

    It 'review-feature.md decisive lines match D5 patterns' {
        $fileLines = @(Get-Content -LiteralPath (Join-Path $script:FixturesDir 'review-feature.md'))
        $feat = SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:FeaturePattern -GroupNum 1
        $feat.Count | Should -BeGreaterThan 0
        ($feat | Where-Object { $_.Captured -eq 'size' }).Count | Should -BeGreaterThan 0
    }

    It 'review-ready-schema.md decisive lines match D5 patterns' {
        $fileLines = @(Get-Content -LiteralPath (Join-Path $script:FixturesDir 'review-ready-schema.md'))
        $schema = SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:SchemaPattern -GroupNum 1
        $schema.Count | Should -BeGreaterThan 0
        $schema[0].Captured | Should -Be 'ready'
        (SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:FeaturePattern).Count | Should -Be 0
    }

    It 'review-not-ready-schema.md decisive lines match D5 patterns' {
        $fileLines = @(Get-Content -LiteralPath (Join-Path $script:FixturesDir 'review-not-ready-schema.md'))
        $schema = SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:SchemaPattern -GroupNum 1
        $schema.Count | Should -BeGreaterThan 0
        $schema[0].Captured | Should -Be 'not-ready'
        (SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:FeaturePattern).Count | Should -Be 0
    }

    It 'review-feature-schema.md decisive lines match D5 patterns' {
        $path = Join-Path $script:FixturesDir 'review-feature-schema.md'
        $fileLines = @(Get-Content -LiteralPath $path)
        [regex]::IsMatch($fileLines[0], '^<!-- persona: ') | Should -BeTrue
        $fileLines[1] | Should -Be '## Verdict: not-ready'
        [regex]::IsMatch($fileLines[2], '^### \[Blocker\] ') | Should -BeTrue
        $fileLines[3] | Should -Be ''
        [regex]::IsMatch($fileLines[4], $script:FeaturePattern) | Should -BeTrue
        $feat = SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:FeaturePattern -GroupNum 1
        ($feat | Where-Object { $_.Captured -eq 'interface' }).Count | Should -BeGreaterThan 0
    }

    It 'review-feature-bad-criterion.md decisive lines match D5 patterns' {
        $fileLines = @(Get-Content -LiteralPath (Join-Path $script:FixturesDir 'review-feature-bad-criterion.md'))
        (SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:MalformedFeaturePattern).Count | Should -BeGreaterThan 0
        (SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:FeaturePattern).Count | Should -Be 0
        $text = SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:TextPattern -GroupNum 1
        $text.Count | Should -BeGreaterThan 0
        $text[-1].Captured | Should -Be 'clean'
    }

    It 'review-both-forms.md decisive lines match D5 patterns' {
        $fileLines = @(Get-Content -LiteralPath (Join-Path $script:FixturesDir 'review-both-forms.md'))
        $schema = SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:SchemaPattern -GroupNum 1
        $text = SearchReviewLinesForD5 -FileLines $fileLines -PatternText $script:TextPattern -GroupNum 1
        $schema.Count | Should -BeGreaterThan 0
        $text.Count | Should -BeGreaterThan 0
        $schema[0].Captured | Should -Be 'not-ready'
        $text[-1].Captured | Should -Be 'clean'
        $schema[0].Index | Should -BeLessThan $text[-1].Index
    }

    $summaryFixtures = @(
        'summary-review-ok.json',
        'summary-worker-ok.json',
        'summary-failed.json'
    )

    It 'summary fixture <_> parses as JSON object' -ForEach $summaryFixtures {
        $path = Join-Path $script:FixturesDir $_
        { Get-Content -Raw -LiteralPath $path | ConvertFrom-Json } | Should -Not -Throw
        $obj = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json
        @(
            'ok', 'timedOut', 'agent', 'model', 'taskId', 'baseSha',
            'worktree', 'reviewFile', 'sessionId', 'error'
        ) | ForEach-Object {
            $obj.PSObject.Properties.Name | Should -Contain $_
        }
    }
}

BeforeAll {
    $script:LightCycleScript = Join-Path $script:RepoRoot 'skills/light-cycle/scripts/light-cycle.ps1'
    $script:SavedLogDir = $env:XAGENT_LOG_DIR
    $script:TestLogDir = Join-Path $TestDrive 'xagent-log'
    New-Item -ItemType Directory -Force -Path $script:TestLogDir | Out-Null
    $env:XAGENT_LOG_DIR = $script:TestLogDir

    function script:Get-LightCycleFunctionScript {
        param([string[]]$Name)
        $path = $script:LightCycleScript
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        $defs = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
        $parts = [System.Collections.Generic.List[string]]::new()
        foreach ($n in $Name) {
            $found = $defs | Where-Object { $_.Name -ceq $n } | Select-Object -First 1
            if (-not $found) { throw "function not found: $n" }
            $parts.Add($found.Extent.Text)
        }
        return [scriptblock]::Create(($parts -join "`n`n"))
    }

    function script:Invoke-LightCycle {
        param(
            [string[]]$Arguments,
            [string]$WorkingDirectory
        )
        $pushed = $false
        try {
            if ($WorkingDirectory) {
                Push-Location -LiteralPath $WorkingDirectory
                $pushed = $true
            }
            $stderrFile = New-TemporaryFile
            try {
                $stdout = & pwsh -NoProfile -File $script:LightCycleScript @Arguments 2> $stderrFile.FullName
                $exitCode = $LASTEXITCODE
            } finally {
                Remove-Item -LiteralPath $stderrFile.FullName -Force -ErrorAction SilentlyContinue
            }
            $raw = if ($null -eq $stdout) { '' } else { ($stdout | Out-String).TrimEnd() }
            $json = $null
            if ($raw) {
                try { $json = $raw | ConvertFrom-Json } catch { }
            }
            [pscustomobject]@{
                ExitCode = $exitCode
                Json     = $json
                Raw      = $raw
            }
        } finally {
            if ($pushed) { Pop-Location }
        }
    }

    function script:Write-CycleFixture {
        param(
            [string]$Repo,
            [string]$CycleName,
            [object]$Cycle
        )
        Test-CycleJson $Cycle | Should -BeTrue
        $dir = Join-Path $Repo '.xagent' 'light-cycle' $CycleName
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $json = $Cycle | ConvertTo-Json -Depth 10
        Set-Content -LiteralPath (Join-Path $dir 'cycle.json') -Value $json -NoNewline -Encoding utf8NoBOM
    }

    function script:New-FakeRun {
        param(
            [Parameter(Mandatory)][string]$Repo,
            [Parameter(Mandatory)][string]$TaskId,
            [string]$Agent = 'cursor',
            [string]$Model = 'composer-2.5',
            [string]$Role = 'preflight',
            [string]$Profile = 'review',
            [string]$ReviewText,
            [bool]$Ok = $true,
            [bool]$TimedOut = $false,
            [string]$SummaryError,
            [string]$BaseSha,
            [string]$Worktree,
            [string]$SessionId,
            [string]$LogModel,
            [switch]$NoLogLine
        )
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $runDir = Join-Path $Repo '.xagent' 'runs' $TaskId
        New-Item -ItemType Directory -Force -Path $runDir | Out-Null
        $promptName = "$stamp-$Agent.prompt.txt"
        Set-Content -LiteralPath (Join-Path $runDir $promptName) -Value 'prompt' -NoNewline
        $reviewPath = $null
        if ($ReviewText) {
            $reviewName = "$stamp-$Agent.review.md"
            $written = Join-Path $runDir $reviewName
            Set-Content -LiteralPath $written -Value $ReviewText -NoNewline
            $root = ([IO.Path]::GetFullPath($Repo)).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
            $rel = [IO.Path]::GetRelativePath($root, [IO.Path]::GetFullPath($written))
            $reviewPath = Join-Path (Get-RunLogRepo $Repo) $rel
        }
        if (-not $BaseSha) {
            $BaseSha = @(& git -C $Repo rev-parse main)[0]
        }
        $repoFull = Get-RunLogRepo $Repo
        if (-not $PSBoundParameters.ContainsKey('LogModel')) { $LogModel = $Model }
        if (-not $NoLogLine) {
            $ts = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss')
            $rec = [ordered]@{
                ts      = $ts
                repo    = $repoFull
                taskId  = $TaskId
                agent   = $Agent
                profile = $Profile
                model   = $LogModel
                role    = $Role
            }
            New-Item -ItemType Directory -Force -Path $script:TestLogDir | Out-Null
            Add-Content -LiteralPath (Join-Path $script:TestLogDir 'runs.jsonl') -Value ($rec | ConvertTo-Json -Compress)
        }
        $errorValue = $null
        if ($PSBoundParameters.ContainsKey('SummaryError')) { $errorValue = $SummaryError }
        $sumDir = Join-Path $Repo '.xagent' 'light-cycle-summaries'
        New-Item -ItemType Directory -Force -Path $sumDir | Out-Null
        $summary = @{
            ok         = $Ok
            timedOut   = $TimedOut
            agent      = $Agent
            model      = $Model
            taskId     = $TaskId
            baseSha    = $BaseSha
            worktree   = $Worktree
            reviewFile = $reviewPath
            sessionId  = $SessionId
            error      = $errorValue
        }
        $sumPath = Join-Path $sumDir "$TaskId.json"
        $summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $sumPath -Encoding utf8NoBOM
        return $sumPath
    }

    function script:Get-RunLogRepo {
        param([string]$Repo)
        $top = @(& git -C $Repo rev-parse --show-toplevel 2>$null)
        if ($LASTEXITCODE -eq 0 -and $top) {
            $text = ([string]$top[0]).Trim().TrimEnd('/').Replace('/', [IO.Path]::DirectorySeparatorChar)
            return [IO.Path]::GetFullPath($text).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
        }
        return ([IO.Path]::GetFullPath($Repo)).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    }

    function script:Start-LightCycle {
        param([string]$Repo, [string]$Name)
        $r = Invoke-LightCycle @('start', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo
        if ($r.ExitCode -ne 0) { throw "start ${Name} failed: $($r.Raw)" }
        return $r
    }

    function script:Write-ChecklistFiles {
        param(
            [string]$Repo,
            [string]$Name,
            [string]$Checklist = "# Fix the status line`n`n- keep the last task`n",
            [string]$FilesJson = '{"primary":["README.md"],"test":"pwsh -NoProfile -Command true","changelog":false}'
        )
        $work = Join-Path $Repo ".xagent/light-cycle/$Name"
        Set-Content -LiteralPath (Join-Path $work 'checklist.md') -Value $Checklist -NoNewline -Encoding utf8NoBOM
        Set-Content -LiteralPath (Join-Path $work 'files.json') -Value $FilesJson -NoNewline -Encoding utf8NoBOM
    }

    function script:Invoke-Record {
        param([string]$Repo, [string]$Name, [string]$Step, [string]$Summary)
        return Invoke-LightCycle @('record', '-Repo', $Repo, '-Name', $Name, '-Step', $Step, '-SummaryFile', $Summary) -WorkingDirectory $Repo
    }

    function script:Read-TestCycle {
        param([string]$Repo, [string]$Name)
        $path = Join-Path $Repo ".xagent/light-cycle/$Name/cycle.json"
        return (Get-Content -Raw -LiteralPath $path | ConvertFrom-Json)
    }

    function script:Get-CycleRuns {
        param($Cycle)
        if ($null -eq $Cycle.runs) { return @() }
        return @($Cycle.runs)
    }

    function script:ConvertTo-CycleTimestampText {
        param($Value)
        if ($Value -is [datetime]) {
            return $Value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        }
        return [string]$Value
    }

    function script:Set-CyclePhase {
        param(
            [string]$Repo,
            [string]$Name,
            [string]$Phase,
            [hashtable]$Counters,
            [array]$Runs,
            [string]$WorkerWorktree
        )
        $main = @(& git -C $Repo rev-parse main)[0]
        $obj = New-CycleBase
        $obj.name = $Name
        $obj.branch = "fix/$Name"
        $obj.phase = $Phase
        $obj.baseSha = $main
        if ($Counters) { $obj.counters = $Counters }
        if ($Runs) { $obj.runs = @($Runs) }
        if ($WorkerWorktree) { $obj.workerWorktree = $WorkerWorktree }
        Write-CycleFixture -Repo $Repo -CycleName $Name -Cycle $obj
    }

    function script:Add-PromptFiles {
        param([string]$Repo, [string]$FolderName, [int]$Count)
        $dir = Join-Path $Repo ".xagent/runs/$FolderName"
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        for ($i = 0; $i -lt $Count; $i++) {
            Set-Content -LiteralPath (Join-Path $dir "extra-$i.prompt.txt") -Value 'p' -NoNewline
        }
    }

    function script:Get-PromptCount {
        param([string]$Repo, [string]$Name)
        $n = 0
        foreach ($id in @("lc-$Name-c1", "lc-$Name-c2", "lc-$Name-w", "lc-$Name-d1", "lc-$Name-d2", "lc-$Name-d3")) {
            $dir = Join-Path $Repo ".xagent/runs/$id"
            if (-not (Test-Path -LiteralPath $dir)) { continue }
            $n += @(Get-ChildItem -LiteralPath $dir -File -Filter '*.prompt.txt').Count
        }
        return $n
    }

    function script:New-WorkerTree {
        param([string]$Repo, [string]$Name)
        $wt = Join-Path $TestDrive ("wt-{0}-{1}" -f $Name, [guid]::NewGuid().ToString('n').Substring(0, 8))
        & git -C $Repo worktree add -b "xagent/lc-$Name-w" $wt "fix/$Name" 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "worktree add failed for $Name" }
        return $wt
    }

    function script:Add-WorktreeCommit {
        param([string]$Worktree, [string]$Message = 'work')
        Set-Content -LiteralPath (Join-Path $Worktree 'change.txt') -Value $Message -NoNewline
        & git -C $Worktree add change.txt 2>&1 | Out-Null
        & git -C $Worktree commit -m $Message 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'worktree commit failed' }
        return @(& git -C $Worktree rev-parse HEAD)[0]
    }

    $script:ReviewModel = 'deepseek-v41-flash-1017-medium'
    $script:WorkerModel = 'composer-2.5'
    $script:TsPattern = '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$'

    Import-Module (Join-Path $PSScriptRoot '../../feature/scripts/WorkGuard.psm1') -Force -ErrorAction Stop -WarningAction SilentlyContinue
}

AfterAll {
    if ($null -ne $script:SavedLogDir) {
        $env:XAGENT_LOG_DIR = $script:SavedLogDir
    } else {
        Remove-Item Env:\XAGENT_LOG_DIR -ErrorAction SilentlyContinue
    }
}

Describe 'light-cycle start' {
    Context 'path rules' {
        BeforeAll {
            $GuardPaths = @(
                'skills/light-cycle/'
                'skills/feature/scripts/'
                'skills/delegate/scripts/'
                'skills/delegate/models.json'
                'skills/delegate/review.schema.json'
                'skills/delegate/personas/light-checklist-standard.md'
                'skills/delegate/personas/light-diff-standard.md'
            )
            . (Get-LightCycleFunctionScript -Name @('Test-PrimaryPath', 'Test-GuardPath'))
        }

        It 'Test-PrimaryPath accepts valid paths' {
            Test-PrimaryPath 'src/a.ps1' | Should -BeTrue
            Test-PrimaryPath 'a' | Should -BeTrue
        }

        It 'Test-PrimaryPath refuses invalid paths' {
            Test-PrimaryPath '' | Should -BeFalse
            Test-PrimaryPath '/a' | Should -BeFalse
            Test-PrimaryPath 'a\b' | Should -BeFalse
            Test-PrimaryPath 'C:/a' | Should -BeFalse
            Test-PrimaryPath 'a*' | Should -BeFalse
            Test-PrimaryPath 'a?' | Should -BeFalse
            Test-PrimaryPath 'a[1]' | Should -BeFalse
            Test-PrimaryPath 'src/../x' | Should -BeFalse
            Test-PrimaryPath 'dir/' | Should -BeFalse
        }

        It 'Test-GuardPath guards existing paths case-insensitively' {
            $repo = New-TestRepo
            New-Item -ItemType Directory -Force (Join-Path $repo 'skills/light-cycle') | Out-Null
            New-Item -ItemType Directory -Force (Join-Path $repo 'skills/delegate') | Out-Null
            Set-Content -LiteralPath (Join-Path $repo 'skills/delegate/models.json') -Value '{}' -NoNewline
            Test-GuardPath -Repository $repo -Path 'Skills/Light-Cycle/SKILL.md' | Should -BeTrue
            Test-GuardPath -Repository $repo -Path 'skills/delegate/models.json' | Should -BeTrue
            Test-GuardPath -Repository $repo -Path 'skills/delegate/models2.json' | Should -BeFalse
            Test-GuardPath -Repository $repo -Path 'skills/feature/scripts/x.ps1' | Should -BeFalse
        }
    }

    It 'starts a cycle on a clean main repo' {
        $repo = New-TestRepo
        $r = Invoke-LightCycle @('start', '-Repo', $repo, '-Name', 'status-last-task') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 0
        $r.Json.ok | Should -BeTrue
        $r.Json.name | Should -Be 'status-last-task'
        $r.Json.phase | Should -Be 'checklist'
        $r.Json.branch | Should -Be 'fix/status-last-task'
        $mainSha = @(& git -C $repo rev-parse main)[0]
        $r.Json.baseSha | Should -Be $mainSha
        & git -C $repo show-ref --verify --quiet 'refs/heads/fix/status-last-task' 2>&1 | Out-Null
        $LASTEXITCODE | Should -Be 0
        $fixTip = @(& git -C $repo rev-parse fix/status-last-task)[0]
        $fixTip | Should -Be $mainSha
        @(& git -C $repo rev-parse --abbrev-ref HEAD)[0] | Should -Be 'main'
        $cyclePath = Join-Path $repo '.xagent/light-cycle/status-last-task/cycle.json'
        Test-Path -LiteralPath $cyclePath | Should -BeTrue
        $cycleJson = Get-Content -Raw -LiteralPath $cyclePath
        Test-Json -Json $cycleJson -SchemaFile $script:CycleSchema | Should -BeTrue
    }

    It 'refuses dirty working tree' {
        $repo = New-TestRepo
        Set-Content -LiteralPath (Join-Path $repo 'README.md') -Value 'dirty' -NoNewline
        $r = Invoke-LightCycle @('start', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'working tree is not clean'
    }

    It 'refuses when not on main' {
        $repo = New-TestRepo
        & git -C $repo branch other 2>&1 | Out-Null
        & git -C $repo switch other 2>&1 | Out-Null
        $r = Invoke-LightCycle @('start', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'not on main'
    }

    It 'refuses when fix branch already exists' {
        $repo = New-TestRepo
        & git -C $repo branch 'fix/x' main 2>&1 | Out-Null
        $r = Invoke-LightCycle @('start', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'branch fix/x already exists'
    }

    It 'refuses when cycle folder already exists' {
        $repo = New-TestRepo
        New-Item -ItemType Directory -Force (Join-Path $repo '.xagent/light-cycle/x') | Out-Null
        $r = Invoke-LightCycle @('start', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'cycle folder already exists: x'
    }

    It 'refuses when matching run folder exists' {
        $repo = New-TestRepo
        New-Item -ItemType Directory -Force (Join-Path $repo '.xagent/runs/lc-x-c1') | Out-Null
        $r = Invoke-LightCycle @('start', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'run folder already exists: lc-x-c1'
    }

    It 'does not refuse unrelated run folder prefix for cycle named status' {
        $repo = New-TestRepo
        New-Item -ItemType Directory -Force (Join-Path $repo '.xagent/runs/lc-status-last-task-c1') | Out-Null
        $r = Invoke-LightCycle @('start', '-Repo', $repo, '-Name', 'status') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 0
        $r.Json.ok | Should -BeTrue
    }

    It 'refuses when a feature is in progress' {
        $repo = New-TestRepo
        New-FeatureBranchByHand -Repo $repo -Name 'busyfeat'
        $r = Invoke-LightCycle @('start', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'a feature is in progress: busyfeat'
    }

    It 'refuses when a light cycle is open' {
        $repo = New-TestRepo
        $obj = New-CycleBase
        $obj.name = 'openone'
        $obj.branch = 'fix/openone'
        Write-CycleFixture -Repo $repo -CycleName 'openone' -Cycle $obj
        $r = Invoke-LightCycle @('start', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'a light cycle is open: openone (checklist)'
    }

    It 'refuses invalid cycle name' {
        $repo = New-TestRepo
        $r = Invoke-LightCycle @('start', '-Repo', $repo, '-Name', 'Bad_Name') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'invalid cycle name'
    }

    It 'refuses while work.lock is held' {
        $repo = New-TestRepo
        $lock = Join-Path $repo '.xagent/work.lock'
        Enter-WorkLock -Path $lock -Busy 'x'
        try {
            $r = Invoke-LightCycle @('start', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
            $r.ExitCode | Should -Be 1
            $r.Json.error | Should -BeExactly 'another session is working in this repo'
        } finally {
            Exit-WorkLock -Path $lock
        }
    }
}

Describe 'light-cycle status' {
    It 'returns empty cycles when light-cycle folder is absent' {
        $repo = New-TestRepo
        $r = Invoke-LightCycle @('status', '-Repo', $repo) -WorkingDirectory $repo
        $r.ExitCode | Should -Be 0
        $r.Json.ok | Should -BeTrue
        @($r.Json.cycles).Count | Should -Be 0
    }

    It 'lists open and stopped cycles' {
        $repo = New-TestRepo
        $open = New-CycleBase
        $open.name = 'alpha'
        $open.branch = 'fix/alpha'
        Write-CycleFixture -Repo $repo -CycleName 'alpha' -Cycle $open
        $stopped = New-CycleBase
        $stopped.name = 'beta'
        $stopped.branch = 'fix/beta'
        $stopped.phase = 'stopped'
        $stopped.stop = @{ reason = 'done'; at = $script:Ts }
        Write-CycleFixture -Repo $repo -CycleName 'beta' -Cycle $stopped
        & git -C $repo branch fix/alpha main 2>&1 | Out-Null
        $r = Invoke-LightCycle @('status', '-Repo', $repo) -WorkingDirectory $repo
        $r.ExitCode | Should -Be 0
        $r.Json.cycles.Count | Should -Be 2
        $r.Json.cycles[0].name | Should -Be 'alpha'
        $r.Json.cycles[0].phase | Should -Be 'checklist'
        $r.Json.cycles[1].name | Should -Be 'beta'
        $r.Json.cycles[1].phase | Should -Be 'stopped'
    }

    It 'reports unreadable cycle.json' {
        $repo = New-TestRepo
        $dir = Join-Path $repo '.xagent/light-cycle/bad'
        New-Item -ItemType Directory -Force $dir | Out-Null
        Set-Content -LiteralPath (Join-Path $dir 'cycle.json') -Value 'not json' -NoNewline
        $r = Invoke-LightCycle @('status', '-Repo', $repo) -WorkingDirectory $repo
        $r.ExitCode | Should -Be 0
        $r.Json.cycles.Count | Should -Be 1
        $r.Json.cycles[0].phase | Should -Be 'unreadable'
        $r.Json.cycles[0].name | Should -Be 'bad'
        $r.Json.cycles[0].branch | Should -BeNullOrEmpty
        $r.Json.cycles[0].nextRunId | Should -BeNullOrEmpty
    }

    It 'sets workerWorktree null when folder is gone' {
        $repo = New-TestRepo
        $obj = New-CycleBase
        $obj.name = 'wt'
        $obj.branch = 'fix/wt'
        $obj.phase = 'executing'
        $obj.workerWorktree = 'C:/missing/worktree'
        Write-CycleFixture -Repo $repo -CycleName 'wt' -Cycle $obj
        $r = Invoke-LightCycle @('status', '-Repo', $repo) -WorkingDirectory $repo
        $r.Json.cycles[0].workerWorktree | Should -BeNullOrEmpty
    }

    It 'computes nextRunId per phase' {
        $repo = New-TestRepo
        $mainSha = @(& git -C $repo rev-parse main)[0]
        $cases = @(
            @{ name = 'p1'; phase = 'checklist'; want = 'lc-p1-c1' }
            @{ name = 'p2'; phase = 'checklist-review'; want = 'lc-p2-c2' }
            @{ name = 'p3'; phase = 'awaiting-approval'; want = $null }
            @{ name = 'p4'; phase = 'executing'; want = 'lc-p4-w' }
        )
        foreach ($c in $cases) {
            $obj = New-CycleBase
            $obj.name = $c.name
            $obj.branch = "fix/$($c.name)"
            $obj.phase = $c.phase
            if ($c.phase -ne 'checklist') { $obj.baseSha = $mainSha }
            Write-CycleFixture -Repo $repo -CycleName $c.name -Cycle $obj
            if ($c.phase -in @('executing', 'diff-review')) {
                & git -C $repo branch "fix/$($c.name)" main 2>&1 | Out-Null
            }
        }
        $dr = New-CycleBase
        $dr.name = 'p5'
        $dr.branch = 'fix/p5'
        $dr.phase = 'diff-review'
        $dr.baseSha = $mainSha
        $dr.runs = @()
        Write-CycleFixture -Repo $repo -CycleName 'p5' -Cycle $dr
        & git -C $repo branch fix/p5 main 2>&1 | Out-Null
        $r = Invoke-LightCycle @('status', '-Repo', $repo) -WorkingDirectory $repo
        foreach ($c in $cases) {
            $item = $r.Json.cycles | Where-Object { $_.name -eq $c.name } | Select-Object -First 1
            $item.nextRunId | Should -Be $c.want
        }
        ($r.Json.cycles | Where-Object { $_.name -eq 'p5' }).nextRunId | Should -Be 'lc-p5-d1'
    }

    It 'nextRunId is null in diff-review when fix branch is gone' {
        $repo = New-TestRepo
        $obj = New-CycleBase
        $obj.name = 'nogit'
        $obj.branch = 'fix/nogit'
        $obj.phase = 'diff-review'
        Write-CycleFixture -Repo $repo -CycleName 'nogit' -Cycle $obj
        $r = Invoke-LightCycle @('status', '-Repo', $repo) -WorkingDirectory $repo
        ($r.Json.cycles | Where-Object { $_.name -eq 'nogit' }).nextRunId | Should -BeNullOrEmpty
    }

    It 'nextRunId is null when ok diff review recorded for fix tip' {
        $repo = New-TestRepo
        $mainSha = @(& git -C $repo rev-parse main)[0]
        & git -C $repo branch fix/hasrev main 2>&1 | Out-Null
        $obj = New-CycleBase
        $obj.name = 'hasrev'
        $obj.branch = 'fix/hasrev'
        $obj.phase = 'diff-review'
        $obj.baseSha = $mainSha
        $obj.runs = @(
            @{
                step          = 'diff-review'
                runId         = 'lc-hasrev-d1'
                ok            = $true
                error         = $null
                agent         = 'cursor'
                model         = 'm'
                family        = 'f'
                commit        = $mainSha
                verdict       = 'clean'
                checklistHash = $null
                filesHash     = $null
                at            = $script:Ts
            }
        )
        Write-CycleFixture -Repo $repo -CycleName 'hasrev' -Cycle $obj
        $r = Invoke-LightCycle @('status', '-Repo', $repo) -WorkingDirectory $repo
        ($r.Json.cycles | Where-Object { $_.name -eq 'hasrev' }).nextRunId | Should -BeNullOrEmpty
    }

    It 'runsLeft decreases with prompt files' {
        $repo = New-TestRepo
        $obj = New-CycleBase
        $obj.name = 'cap'
        $obj.branch = 'fix/cap'
        Write-CycleFixture -Repo $repo -CycleName 'cap' -Cycle $obj
        New-FakeRun -Repo $repo -TaskId 'lc-cap-c1' | Out-Null
        New-FakeRun -Repo $repo -TaskId 'lc-cap-w' | Out-Null
        $r = Invoke-LightCycle @('status', '-Repo', $repo) -WorkingDirectory $repo
        ($r.Json.cycles | Where-Object { $_.name -eq 'cap' }).runsLeft | Should -Be 10
    }
}

Describe 'light-cycle stop' {
    It 'stops an open cycle' {
        $repo = New-TestRepo
        $obj = New-CycleBase
        $obj.name = 'stopme'
        $obj.branch = 'fix/stopme'
        Write-CycleFixture -Repo $repo -CycleName 'stopme' -Cycle $obj
        $r = Invoke-LightCycle @('stop', '-Repo', $repo, '-Name', 'stopme', '-Reason', 'user dropped') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'stopped'
        $r.Json.reason | Should -Be 'user dropped'
        $cycle = Get-Content -Raw -LiteralPath (Join-Path $repo '.xagent/light-cycle/stopme/cycle.json') | ConvertFrom-Json
        $cycle.phase | Should -Be 'stopped'
        $cycle.stop.reason | Should -Be 'user dropped'
    }

    It 'refuses to stop a merged cycle' {
        $repo = New-TestRepo
        $obj = New-CycleBase
        $obj.name = 'merged'
        $obj.branch = 'fix/merged'
        $obj.phase = 'merged'
        Write-CycleFixture -Repo $repo -CycleName 'merged' -Cycle $obj
        $r = Invoke-LightCycle @('stop', '-Repo', $repo, '-Name', 'merged', '-Reason', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'cycle is merged'
    }

    It 'rebuilds unreadable cycle.json into schema-valid stopped record' {
        $repo = New-TestRepo
        $dir = Join-Path $repo '.xagent/light-cycle/corrupt'
        New-Item -ItemType Directory -Force $dir | Out-Null
        Set-Content -LiteralPath (Join-Path $dir 'cycle.json') -Value '{bad' -NoNewline
        $r = Invoke-LightCycle @('stop', '-Repo', $repo, '-Name', 'corrupt', '-Reason', 'reset') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 0
        $raw = Get-Content -Raw -LiteralPath (Join-Path $dir 'cycle.json')
        Test-Json -Json $raw -SchemaFile $script:CycleSchema | Should -BeTrue
        $cycle = $raw | ConvertFrom-Json
        $cycle.phase | Should -Be 'stopped'
        $cycle.stop.reason | Should -Be 'reset'
        $cycle.runs.Count | Should -Be 0
    }

    It 'requires reason' {
        $repo = New-TestRepo
        $r = Invoke-LightCycle @('stop', '-Repo', $repo, '-Name', 'x', '-Reason', '') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'reason required'
    }

    Context 'not implemented' {
        It 'merge is not implemented' {
            $repo = New-TestRepo
            $r = Invoke-LightCycle @('merge', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
            $r.ExitCode | Should -Be 1
            $r.Json.error | Should -BeExactly 'not implemented: merge'
        }
    }
}

Describe 'light-cycle verdict' {
    BeforeAll {
        . (Get-LightCycleFunctionScript -Name @('Get-ReviewVerdict'))
    }

    It 'fixture <name> yields <want>' -ForEach @(
        $script:ExpectedVerdict.GetEnumerator() | ForEach-Object { @{ name = $_.Key; want = $_.Value } }
    ) {
        $path = Join-Path $script:FixturesDir $name
        Get-ReviewVerdict -Path $path | Should -BeExactly $want
    }

    It 'REALLY-A-FEATURE with a criterion is feature' {
        Get-ReviewVerdict -Lines @(
            'The change adds a public command.'
            'REALLY-A-FEATURE: interface "Add exported Get-Status cmdlet"'
            'VERDICT: clean'
        ) | Should -BeExactly 'feature'
    }

    It 'REALLY-A-FEATURE without a criterion turns clean into findings' {
        Get-ReviewVerdict -Lines @(
            'REALLY-A-FEATURE: because it is big'
            'VERDICT: clean'
        ) | Should -BeExactly 'findings'
    }
}

Describe 'light-cycle record' {
    It 'refuses an invalid step' {
        $repo = New-TestRepo
        $name = 'rec-step'
        Start-LightCycle $repo $name | Out-Null
        $r = Invoke-LightCycle @('record', '-Repo', $repo, '-Name', $name, '-Step', 'Worker', '-SummaryFile', (Join-Path $TestDrive 'missing-summary.json')) -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'invalid step'
    }

    It 'refuses a missing summary file' {
        $repo = New-TestRepo
        $name = 'rec-sum'
        Start-LightCycle $repo $name | Out-Null
        $r = Invoke-Record $repo $name 'checklist-review' (Join-Path $TestDrive 'no-such-summary.json')
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'summary file is missing or unreadable'
    }

    It 'refuses an unreadable summary file' {
        $repo = New-TestRepo
        $name = 'rec-badsum'
        Start-LightCycle $repo $name | Out-Null
        $bad = Join-Path $TestDrive 'bad-summary.json'
        Set-Content -LiteralPath $bad -Value '{not json' -NoNewline
        $r = Invoke-Record $repo $name 'checklist-review' $bad
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'summary file is missing or unreadable'
    }

    It 'refuses a record in the wrong phase' {
        $repo = New-TestRepo
        $name = 'rec-phase'
        Start-LightCycle $repo $name | Out-Null
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-w" -Model $script:WorkerModel
        $r = Invoke-Record $repo $name 'worker' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'record -Step worker is not allowed in phase checklist'
    }

    It 'refuses a run id that is not next' {
        $repo = New-TestRepo
        $name = 'rec-id'
        Start-LightCycle $repo $name | Out-Null
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c2" -Model $script:ReviewModel -ReviewText "VERDICT: clean"
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly "run id is lc-$name-c2, expected lc-$name-c1"
    }

    It 'refuses a missing run folder' {
        $repo = New-TestRepo
        $name = 'rec-folder'
        Start-LightCycle $repo $name | Out-Null
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "VERDICT: clean"
        Remove-Item -LiteralPath (Join-Path $repo ".xagent/runs/lc-$name-c1") -Recurse -Force
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly "run folder is missing: lc-$name-c1"
    }

    It 'refuses a succeeded run with no runs.jsonl line' {
        $repo = New-TestRepo
        $name = 'rec-nolog'
        Start-LightCycle $repo $name | Out-Null
        Write-ChecklistFiles $repo $name
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "VERDICT: clean" -NoLogLine
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly "no runs.jsonl line for lc-$name-c1"
    }

    It 'refuses a model mismatch' {
        $repo = New-TestRepo
        $name = 'rec-mismatch'
        Start-LightCycle $repo $name | Out-Null
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model 'composer-2.5' -LogModel 'grok-4.7-high' -ReviewText "VERDICT: clean"
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'model mismatch: summary composer-2.5, runs.jsonl grok-4.7-high'
    }

    It 'refuses a blocked model' {
        $repo = New-TestRepo
        $name = 'rec-blocked'
        Start-LightCycle $repo $name | Out-Null
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model 'claude-test-model' -ReviewText "VERDICT: clean"
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'blocked model: claude-test-model'
    }

    It 'refuses a missing review file' {
        $repo = New-TestRepo
        $name = 'rec-norev'
        Start-LightCycle $repo $name | Out-Null
        Write-ChecklistFiles $repo $name
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'review file is missing or outside the run folder'
    }

    It 'refuses a review file outside the run folder' {
        $repo = New-TestRepo
        $name = 'rec-outside'
        Start-LightCycle $repo $name | Out-Null
        Write-ChecklistFiles $repo $name
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "VERDICT: clean"
        $outside = Join-Path $TestDrive 'outside-review.md'
        Set-Content -LiteralPath $outside -Value "VERDICT: clean" -NoNewline
        $obj = Get-Content -Raw -LiteralPath $sum | ConvertFrom-Json
        $obj.reviewFile = $outside
        $obj | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $sum -Encoding utf8NoBOM
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'review file is missing or outside the run folder'
    }

    It 'refuses a missing checklist.md' {
        $repo = New-TestRepo
        $name = 'rec-nocheck'
        Start-LightCycle $repo $name | Out-Null
        $files = Join-Path $repo ".xagent/light-cycle/$name/files.json"
        Set-Content -LiteralPath $files -Value '{"primary":["README.md"],"test":"pwsh -NoProfile -Command true","changelog":false}' -NoNewline
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "VERDICT: clean"
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'checklist.md is missing'
    }

    It 'refuses a missing files.json' {
        $repo = New-TestRepo
        $name = 'rec-nofiles'
        Start-LightCycle $repo $name | Out-Null
        Set-Content -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/checklist.md") -Value "# Fix the status line`n" -NoNewline
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "VERDICT: clean"
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'files.json is missing'
    }

    It 'refuses when cycle.json is missing and does not create a folder' {
        $repo = New-TestRepo
        $name = 'rec-nocycle'
        $sum = Join-Path $TestDrive 'orphan-summary.json'
        Set-Content -LiteralPath $sum -Value '{"ok":true,"taskId":"lc-rec-nocycle-c1"}' -NoNewline
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'cycle.json is missing or unreadable: rec-nocycle'
        Test-Path -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name") | Should -BeFalse
    }

    It 'refuses an invalid cycle name' {
        $repo = New-TestRepo
        $r = Invoke-LightCycle @('record', '-Repo', $repo, '-Name', 'Bad_Name', '-Step', 'checklist-review', '-SummaryFile', (Join-Path $TestDrive 'x.json')) -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'invalid cycle name'
    }

    It 'refuses while the cycle lock is held' {
        $repo = New-TestRepo
        $name = 'rec-lock'
        Start-LightCycle $repo $name | Out-Null
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "VERDICT: clean"
        $lock = Join-Path $repo ".xagent/light-cycle/$name/.lock"
        Enter-WorkLock -Path $lock -Busy 'x'
        try {
            $r = Invoke-Record $repo $name 'checklist-review' $sum
            $r.ExitCode | Should -Be 1
            $r.Json.error | Should -BeExactly 'another session is working on this cycle'
        } finally {
            Exit-WorkLock -Path $lock
        }
    }

    It 'stores a clean checklist review and moves to awaiting-approval' {
        $repo = New-TestRepo
        $name = 'rec-clean'
        Start-LightCycle $repo $name | Out-Null
        Write-ChecklistFiles $repo $name
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "Looks coherent.`nVERDICT: clean" -Role 'readiness'
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.ok | Should -BeTrue
        $r.Json.name | Should -Be $name
        $r.Json.phase | Should -Be 'awaiting-approval'
        $r.Json.step | Should -Be 'checklist-review'
        $r.Json.runId | Should -Be "lc-$name-c1"
        $r.Json.verdict | Should -Be 'clean'
        $r.Json.agent | Should -Be 'cursor'
        $r.Json.model | Should -Be $script:ReviewModel
        $r.Json.nextRunId | Should -BeNullOrEmpty
        $cycle = Read-TestCycle $repo $name
        $cycle.phase | Should -Be 'awaiting-approval'
        $cycle.counters.checklistReviews | Should -Be 1
        $runs = Get-CycleRuns $cycle
        $runs.Count | Should -Be 1
        $runs[0].ok | Should -BeTrue
        $runs[0].verdict | Should -Be 'clean'
        $runs[0].family | Should -Be 'deepseek'
        $runs[0].model | Should -Be $script:ReviewModel
        $runs[0].commit | Should -Be (@(& git -C $repo rev-parse main)[0])
        $checkHash = (Get-FileHash -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/checklist.md") -Algorithm SHA256).Hash.ToLowerInvariant()
        $filesHash = (Get-FileHash -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/files.json") -Algorithm SHA256).Hash.ToLowerInvariant()
        $runs[0].checklistHash | Should -Be $checkHash
        $runs[0].filesHash | Should -Be $filesHash
        (ConvertTo-CycleTimestampText $runs[0].at) | Should -Match $script:TsPattern
        Test-Path -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/.lock") | Should -BeFalse
        $raw = Get-Content -Raw -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/cycle.json")
        Test-Json -Json $raw -SchemaFile $script:CycleSchema | Should -BeTrue
    }

    It 'moves findings on the first checklist review to checklist-review' {
        $repo = New-TestRepo
        $name = 'rec-find1'
        Start-LightCycle $repo $name | Out-Null
        Write-ChecklistFiles $repo $name
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "Thin rationale.`nVERDICT: findings"
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'checklist-review'
        $r.Json.verdict | Should -Be 'findings'
        $r.Json.nextRunId | Should -Be "lc-$name-c2"
        (Read-TestCycle $repo $name).counters.checklistReviews | Should -Be 1
    }

    It 'moves findings on the second checklist review to awaiting-approval' {
        $repo = New-TestRepo
        $name = 'rec-find2'
        Start-LightCycle $repo $name | Out-Null
        Write-ChecklistFiles $repo $name
        $first = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "VERDICT: findings"
        $r1 = Invoke-Record $repo $name 'checklist-review' $first
        $r1.ExitCode | Should -Be 0
        $second = New-FakeRun -Repo $repo -TaskId "lc-$name-c2" -Model $script:ReviewModel -ReviewText "Still open.`nVERDICT: findings"
        $r2 = Invoke-Record $repo $name 'checklist-review' $second
        $r2.ExitCode | Should -Be 0
        $r2.Json.phase | Should -Be 'awaiting-approval'
        $r2.Json.verdict | Should -Be 'findings'
        $r2.Json.nextRunId | Should -BeNullOrEmpty
        $cycle = Read-TestCycle $repo $name
        $cycle.counters.checklistReviews | Should -Be 2
        (Get-CycleRuns $cycle).Count | Should -Be 2
    }

    It 'stops on a feature verdict' {
        $repo = New-TestRepo
        $name = 'rec-feat'
        Start-LightCycle $repo $name | Out-Null
        Write-ChecklistFiles $repo $name
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "REALLY-A-FEATURE: size `"too big`"`nVERDICT: findings"
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'stopped'
        $r.Json.verdict | Should -Be 'feature'
        $r.Json.nextRunId | Should -BeNullOrEmpty
        $cycle = Read-TestCycle $repo $name
        $cycle.phase | Should -Be 'stopped'
        $cycle.stop.reason | Should -BeExactly 'review verdict: feature'
        (ConvertTo-CycleTimestampText $cycle.stop.at) | Should -Match $script:TsPattern
        (Get-CycleRuns $cycle)[0].verdict | Should -Be 'feature'
    }

    It 'stores a failed run without changing phase or nextRunId' {
        $repo = New-TestRepo
        $name = 'rec-fail'
        Start-LightCycle $repo $name | Out-Null
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model 'composer-2.5' -LogModel 'grok-4.7-high' -Ok $false -SummaryError 'worker failed'
        $before = (Read-TestCycle $repo $name).phase
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be $before
        $r.Json.verdict | Should -BeNullOrEmpty
        $r.Json.nextRunId | Should -Be "lc-$name-c1"
        $r.Json.model | Should -Be 'grok-4.7-high'
        $r.Json.agent | Should -Be 'cursor'
        $cycle = Read-TestCycle $repo $name
        $cycle.phase | Should -Be 'checklist'
        $cycle.counters.checklistReviews | Should -Be 0
        $run = (Get-CycleRuns $cycle)[0]
        $run.ok | Should -BeFalse
        $run.error | Should -BeExactly 'worker failed'
        $run.model | Should -Be 'grok-4.7-high'
        $run.family | Should -BeNullOrEmpty
        $run.commit | Should -BeNullOrEmpty
        $run.verdict | Should -BeNullOrEmpty
        $run.checklistHash | Should -BeNullOrEmpty
        $run.filesHash | Should -BeNullOrEmpty
    }

    It 'stores a timed-out run as failed with no log line' {
        $repo = New-TestRepo
        $name = 'rec-timeout'
        Start-LightCycle $repo $name | Out-Null
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -Ok $true -TimedOut $true -NoLogLine
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'checklist'
        $r.Json.nextRunId | Should -Be "lc-$name-c1"
        $r.Json.model | Should -BeNullOrEmpty
        $r.Json.agent | Should -Be 'cursor'
        $r.Json.verdict | Should -BeNullOrEmpty
        $run = (Get-CycleRuns (Read-TestCycle $repo $name))[0]
        $run.ok | Should -BeFalse
        $run.error | Should -BeExactly 'timed out'
        $run.model | Should -BeNullOrEmpty
    }

    It 'unrecorded run folder prompt files count toward the cap' {
        $repo = New-TestRepo
        $name = 'rec-uncount'
        Start-LightCycle $repo $name | Out-Null
        Write-ChecklistFiles $repo $name
        Add-PromptFiles -Repo $repo -FolderName "lc-$name-w" -Count 11
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "VERDICT: clean"
        (Get-PromptCount $repo $name) | Should -Be 12
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'stopped'
        $cycle = Read-TestCycle $repo $name
        $cycle.stop.reason | Should -BeExactly 'model run cap reached'
        $cycle.counters.workerRuns | Should -Be 0
        (Get-CycleRuns $cycle)[0].step | Should -Be 'checklist-review'
    }

    It 'record after the 12th launch stores the run and stops' {
        $repo = New-TestRepo
        $name = 'rec-cap'
        Start-LightCycle $repo $name | Out-Null
        Write-ChecklistFiles $repo $name
        Add-PromptFiles -Repo $repo -FolderName "lc-$name-c1" -Count 1
        foreach ($suffix in @('c2', 'w', 'd1', 'd2', 'd3')) {
            Add-PromptFiles -Repo $repo -FolderName "lc-$name-$suffix" -Count 2
        }
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "VERDICT: clean"
        (Get-PromptCount $repo $name) | Should -Be 12
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.ok | Should -BeTrue
        $r.Json.phase | Should -Be 'stopped'
        $r.Json.verdict | Should -Be 'clean'
        $r.Json.nextRunId | Should -BeNullOrEmpty
        $cycle = Read-TestCycle $repo $name
        $cycle.phase | Should -Be 'stopped'
        $cycle.stop.reason | Should -BeExactly 'model run cap reached'
        (ConvertTo-CycleTimestampText $cycle.stop.at) | Should -Match $script:TsPattern
        $runs = Get-CycleRuns $cycle
        $runs.Count | Should -Be 1
        $runs[0].ok | Should -BeTrue
        $runs[0].verdict | Should -Be 'clean'
        $runs[0].runId | Should -Be "lc-$name-c1"
    }

    It 'stores a failed run at the model cap and stops' {
        $repo = New-TestRepo
        $name = 'rec-failcap'
        Start-LightCycle $repo $name | Out-Null
        Add-PromptFiles -Repo $repo -FolderName "lc-$name-d1" -Count 11
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -Ok $false -SummaryError 'launch failed'
        (Get-PromptCount $repo $name) | Should -Be 12
        $r = Invoke-Record $repo $name 'checklist-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'stopped'
        $cycle = Read-TestCycle $repo $name
        $cycle.stop.reason | Should -BeExactly 'model run cap reached'
        $run = (Get-CycleRuns $cycle)[0]
        $run.ok | Should -BeFalse
        $run.error | Should -BeExactly 'launch failed'
        $cycle.counters.checklistReviews | Should -Be 0
    }

    It 'reads runs.jsonl under LOCALAPPDATA when XAGENT_LOG_DIR is unset' {
        $repo = New-TestRepo
        $name = 'rec-local'
        Start-LightCycle $repo $name | Out-Null
        Write-ChecklistFiles $repo $name
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-c1" -Model $script:ReviewModel -ReviewText "VERDICT: clean" -NoLogLine
        $savedLog = $env:XAGENT_LOG_DIR
        $savedLocal = $env:LOCALAPPDATA
        try {
            $local = Join-Path $TestDrive 'localappdata-rec'
            $xagent = Join-Path $local 'xagent'
            New-Item -ItemType Directory -Force -Path $xagent | Out-Null
            $repoFull = Get-RunLogRepo $repo
            $line = @{ ts = '2026-12-09T00:00:00'; repo = $repoFull; taskId = "lc-$name-c1"; agent = 'cursor'; profile = 'review'; model = $script:ReviewModel; role = 'readiness' } | ConvertTo-Json -Compress
            Set-Content -LiteralPath (Join-Path $xagent 'runs.jsonl') -Value $line -NoNewline -Encoding utf8NoBOM
            $env:LOCALAPPDATA = $local
            Remove-Item Env:\XAGENT_LOG_DIR
            $r = Invoke-Record $repo $name 'checklist-review' $sum
            $r.ExitCode | Should -Be 0
            $r.Json.model | Should -Be $script:ReviewModel
            $r.Json.phase | Should -Be 'awaiting-approval'
        } finally {
            if ($null -ne $savedLog) { $env:XAGENT_LOG_DIR = $savedLog } else { Remove-Item Env:\XAGENT_LOG_DIR -ErrorAction SilentlyContinue }
            if ($null -ne $savedLocal) { $env:LOCALAPPDATA = $savedLocal } else { Remove-Item Env:\LOCALAPPDATA -ErrorAction SilentlyContinue }
        }
    }

    It 'refuses a missing worker worktree' {
        $repo = New-TestRepo
        $name = 'rec-nowt'
        Start-LightCycle $repo $name | Out-Null
        Set-CyclePhase -Repo $repo -Name $name -Phase 'executing'
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-w" -Model $script:WorkerModel -Worktree (Join-Path $TestDrive 'missing-wt') -Profile 'code' -Role 'worker'
        $r = Invoke-Record $repo $name 'worker' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'worker worktree is missing'
    }

    It 'refuses a worker worktree with uncommitted changes' {
        $repo = New-TestRepo
        $name = 'rec-dirty'
        Start-LightCycle $repo $name | Out-Null
        Set-CyclePhase -Repo $repo -Name $name -Phase 'executing'
        $wt = New-WorkerTree $repo $name
        Set-Content -LiteralPath (Join-Path $wt 'notes.txt') -Value 'dirty' -NoNewline
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-w" -Model $script:WorkerModel -Worktree $wt -Profile 'code' -Role 'worker'
        $r = Invoke-Record $repo $name 'worker' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'worker worktree has uncommitted changes'
    }

    It 'refuses a missing fix branch before moving it' {
        $repo = New-TestRepo
        $name = 'rec-nobranch'
        Start-LightCycle $repo $name | Out-Null
        Set-CyclePhase -Repo $repo -Name $name -Phase 'executing'
        $wt = New-WorkerTree $repo $name
        & git -C $repo branch -D "fix/$name" 2>&1 | Out-Null
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-w" -Model $script:WorkerModel -Worktree $wt -Profile 'code' -Role 'worker'
        $r = Invoke-Record $repo $name 'worker' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly "branch fix/$name is missing"
    }

    It 'refuses a worker head that is not a strict descendant' {
        $repo = New-TestRepo
        $name = 'rec-desc'
        Start-LightCycle $repo $name | Out-Null
        Set-CyclePhase -Repo $repo -Name $name -Phase 'executing'
        $wt = New-WorkerTree $repo $name
        $before = @(& git -C $repo rev-parse "fix/$name")[0]
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-w" -Model $script:WorkerModel -Worktree $wt -Profile 'code' -Role 'worker'
        $r = Invoke-Record $repo $name 'worker' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly "worker head is not a strict descendant of fix/$name"
        @(& git -C $repo rev-parse "fix/$name")[0] | Should -Be $before
    }

    It 'refuses when the worker run cap is already reached' {
        $repo = New-TestRepo
        $name = 'rec-wcap'
        Start-LightCycle $repo $name | Out-Null
        Set-CyclePhase -Repo $repo -Name $name -Phase 'executing' -Counters @{ checklistReviews = 1; workerRuns = 3; diffReviews = 0; tests = 0 }
        $wt = New-WorkerTree $repo $name
        $head = Add-WorktreeCommit $wt 'fourth'
        $before = @(& git -C $repo rev-parse "fix/$name")[0]
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-w" -Model $script:WorkerModel -Worktree $wt -Profile 'code' -Role 'worker'
        $r = Invoke-Record $repo $name 'worker' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'worker run cap reached'
        @(& git -C $repo rev-parse "fix/$name")[0] | Should -Be $before
        @(& git -C $repo rev-parse "fix/$name")[0] | Should -Not -Be $head
    }

    It 'records a worker run and moves fix to the worktree head' {
        $repo = New-TestRepo
        $name = 'rec-worker'
        Start-LightCycle $repo $name | Out-Null
        Set-CyclePhase -Repo $repo -Name $name -Phase 'executing'
        $wt = New-WorkerTree $repo $name
        $head = Add-WorktreeCommit $wt 'implement'
        New-Item -ItemType Directory -Force (Join-Path $wt '__pycache__') | Out-Null
        Set-Content -LiteralPath (Join-Path $wt '__pycache__/a.pyc') -Value 'cache' -NoNewline
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-w" -Model $script:WorkerModel -Worktree $wt -Profile 'code' -Role 'worker'
        $r = Invoke-Record $repo $name 'worker' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'diff-review'
        $r.Json.step | Should -Be 'worker'
        $r.Json.runId | Should -Be "lc-$name-w"
        $r.Json.verdict | Should -BeNullOrEmpty
        $r.Json.model | Should -Be $script:WorkerModel
        $r.Json.nextRunId | Should -Be "lc-$name-d1"
        @(& git -C $repo rev-parse --abbrev-ref HEAD)[0] | Should -Be 'main'
        @(& git -C $repo rev-parse "fix/$name")[0] | Should -Be $head
        $cycle = Read-TestCycle $repo $name
        $cycle.phase | Should -Be 'diff-review'
        $cycle.workerWorktree | Should -Be $wt
        $cycle.counters.workerRuns | Should -Be 1
        $run = (Get-CycleRuns $cycle)[0]
        $run.commit | Should -Be $head
        $run.family | Should -Be 'composer'
        $run.verdict | Should -BeNullOrEmpty
        $run.checklistHash | Should -BeNullOrEmpty
        $run.filesHash | Should -BeNullOrEmpty
        $raw = Get-Content -Raw -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/cycle.json")
        Test-Json -Json $raw -SchemaFile $script:CycleSchema | Should -BeTrue
    }

    It 'refuses a diff review that is not on the fix tip' {
        $repo = New-TestRepo
        $name = 'rec-tip'
        Start-LightCycle $repo $name | Out-Null
        Set-CyclePhase -Repo $repo -Name $name -Phase 'diff-review' -Counters @{ checklistReviews = 1; workerRuns = 1; diffReviews = 0; tests = 0 }
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-d1" -Model $script:ReviewModel -BaseSha ('b' * 40) -ReviewText "VERDICT: clean" -Role 'judge-c'
        $r = Invoke-Record $repo $name 'diff-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly "diff review is not on the fix/$name tip"
    }

    It 'refuses a same-family diff review' {
        $repo = New-TestRepo
        $name = 'rec-family'
        Start-LightCycle $repo $name | Out-Null
        $main = @(& git -C $repo rev-parse main)[0]
        $workerRun = @{
            step = 'worker'; runId = "lc-$name-w"; ok = $true; error = $null
            agent = 'cursor'; model = $script:WorkerModel; family = 'composer'; commit = $main
            verdict = $null; checklistHash = $null; filesHash = $null; at = $script:Ts
        }
        Set-CyclePhase -Repo $repo -Name $name -Phase 'diff-review' -Counters @{ checklistReviews = 1; workerRuns = 1; diffReviews = 0; tests = 0 } -Runs @($workerRun)
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-d1" -Model $script:WorkerModel -BaseSha $main -ReviewText "VERDICT: clean" -Role 'judge-c'
        $r = Invoke-Record $repo $name 'diff-review' $sum
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'diff review family matches the worker: composer'
        (Get-CycleRuns (Read-TestCycle $repo $name)).Count | Should -Be 1
    }

    It 'records a clean diff review from another family and stays in diff-review' {
        $repo = New-TestRepo
        $name = 'rec-diff'
        Start-LightCycle $repo $name | Out-Null
        $main = @(& git -C $repo rev-parse main)[0]
        $workerRun = @{
            step = 'worker'; runId = "lc-$name-w"; ok = $true; error = $null
            agent = 'cursor'; model = $script:WorkerModel; family = 'composer'; commit = $main
            verdict = $null; checklistHash = $null; filesHash = $null; at = $script:Ts
        }
        Set-CyclePhase -Repo $repo -Name $name -Phase 'diff-review' -Counters @{ checklistReviews = 1; workerRuns = 1; diffReviews = 0; tests = 0 } -Runs @($workerRun)
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-d1" -Model $script:ReviewModel -BaseSha $main -ReviewText "Item table.`nVERDICT: clean" -Role 'judge-c'
        $r = Invoke-Record $repo $name 'diff-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'diff-review'
        $r.Json.verdict | Should -Be 'clean'
        $r.Json.model | Should -Be $script:ReviewModel
        $r.Json.nextRunId | Should -BeNullOrEmpty
        $cycle = Read-TestCycle $repo $name
        $cycle.phase | Should -Be 'diff-review'
        $cycle.counters.diffReviews | Should -Be 1
        $run = (Get-CycleRuns $cycle)[1]
        $run.family | Should -Be 'deepseek'
        $run.commit | Should -Be $main
        $run.checklistHash | Should -BeNullOrEmpty
        $run.filesHash | Should -BeNullOrEmpty
    }

    It 'sends diff findings back to executing while worker runs remain' {
        $repo = New-TestRepo
        $name = 'rec-back'
        Start-LightCycle $repo $name | Out-Null
        $main = @(& git -C $repo rev-parse main)[0]
        Set-CyclePhase -Repo $repo -Name $name -Phase 'diff-review' -Counters @{ checklistReviews = 1; workerRuns = 1; diffReviews = 0; tests = 0 }
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-d1" -Model $script:ReviewModel -BaseSha $main -ReviewText "VERDICT: findings"
        $r = Invoke-Record $repo $name 'diff-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'executing'
        $r.Json.verdict | Should -Be 'findings'
        $r.Json.nextRunId | Should -Be "lc-$name-w"
    }

    It 'stops when diff findings exhaust worker runs' {
        $repo = New-TestRepo
        $name = 'rec-exh'
        Start-LightCycle $repo $name | Out-Null
        $main = @(& git -C $repo rev-parse main)[0]
        Set-CyclePhase -Repo $repo -Name $name -Phase 'diff-review' -Counters @{ checklistReviews = 1; workerRuns = 3; diffReviews = 2; tests = 0 }
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-d1" -Model $script:ReviewModel -BaseSha $main -ReviewText "VERDICT: findings"
        $r = Invoke-Record $repo $name 'diff-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'stopped'
        $cycle = Read-TestCycle $repo $name
        $cycle.stop.reason | Should -BeExactly 'worker runs exhausted'
        (ConvertTo-CycleTimestampText $cycle.stop.at) | Should -Match $script:TsPattern
        (Get-CycleRuns $cycle)[0].verdict | Should -Be 'findings'
    }

    It 'stops a diff review on a feature verdict' {
        $repo = New-TestRepo
        $name = 'rec-dfeat'
        Start-LightCycle $repo $name | Out-Null
        $main = @(& git -C $repo rev-parse main)[0]
        Set-CyclePhase -Repo $repo -Name $name -Phase 'diff-review' -Counters @{ checklistReviews = 1; workerRuns = 1; diffReviews = 0; tests = 0 }
        $sum = New-FakeRun -Repo $repo -TaskId "lc-$name-d1" -Model $script:ReviewModel -BaseSha $main -ReviewText "REALLY-A-FEATURE: trade-off `"keep both formats`""
        $r = Invoke-Record $repo $name 'diff-review' $sum
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'stopped'
        $r.Json.verdict | Should -Be 'feature'
        (Read-TestCycle $repo $name).stop.reason | Should -BeExactly 'review verdict: feature'
    }
}

Describe 'light-cycle approve' {
    function script:Enter-AwaitingApproval {
        param(
            [string]$Repo,
            [string]$Name,
            [string]$Checklist = "# Fix the status line`n`n- keep the last task`n",
            [string]$FilesJson = '{"primary":["README.md"],"test":"pwsh -NoProfile -Command true","changelog":false}'
        )
        Start-LightCycle $Repo $Name | Out-Null
        Write-ChecklistFiles -Repo $Repo -Name $Name -Checklist $Checklist -FilesJson $FilesJson
        $sum = New-FakeRun -Repo $Repo -TaskId "lc-$Name-c1" -Model $script:ReviewModel -ReviewText "Looks coherent.`nVERDICT: clean" -Role 'readiness'
        $rec = Invoke-Record $Repo $Name 'checklist-review' $sum
        if ($rec.ExitCode -ne 0) { throw "record failed: $($rec.Raw)" }
        return $rec
    }

    It 'stores and prints the checklist title' {
        $repo = New-TestRepo
        $name = 'ap-ok'
        Enter-AwaitingApproval $repo $name | Out-Null
        $hash = (Get-FileHash -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/checklist.md") -Algorithm SHA256).Hash.ToLowerInvariant()
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'ship it') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 0
        $r.Json.ok | Should -BeTrue
        $r.Json.name | Should -Be $name
        $r.Json.phase | Should -Be 'executing'
        $r.Json.checklistHash | Should -Be $hash
        $r.Json.title | Should -BeExactly 'Fix the status line'
        $cycle = Read-TestCycle $repo $name
        $cycle.phase | Should -Be 'executing'
        $cycle.title | Should -BeExactly 'Fix the status line'
        $cycle.approved.quote | Should -BeExactly 'ship it'
        $cycle.approved.checklistHash | Should -Be $hash
        $cycle.approved.filesHash | Should -Be (Get-FileHash -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/files.json") -Algorithm SHA256).Hash.ToLowerInvariant()
        (ConvertTo-CycleTimestampText $cycle.approved.at) | Should -Match $script:TsPattern
        $raw = Get-Content -Raw -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/cycle.json")
        Test-Json -Json $raw -SchemaFile $script:CycleSchema | Should -BeTrue
    }

    It 'cuts a long title with Limit-CommitMessage' {
        $repo = New-TestRepo
        $name = 'ap-long'
        $line = '# ' + ('status line ' * 12)
        $stripped = [regex]::Replace($line, '^[#\s]+', '')
        $want = Limit-CommitMessage $stripped
        Enter-AwaitingApproval $repo $name -Checklist ($line + "`n") | Out-Null
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'yes') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 0
        $r.Json.title | Should -BeExactly $want
        (Read-TestCycle $repo $name).title | Should -BeExactly $want
    }

    It 'refuses an empty quote' {
        $repo = New-TestRepo
        $name = 'ap-quote'
        Enter-AwaitingApproval $repo $name | Out-Null
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', '') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'quote required'
    }

    It 'refuses approve in the wrong phase' {
        $repo = New-TestRepo
        $name = 'ap-phase'
        Start-LightCycle $repo $name | Out-Null
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'yes') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'approve is not allowed in phase checklist'
    }

    It 'refuses when checklist or files changed since the last checklist review' {
        $repo = New-TestRepo
        $name = 'ap-hash'
        Enter-AwaitingApproval $repo $name | Out-Null
        Add-Content -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/checklist.md") -Value 'edited' -Encoding utf8NoBOM
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'yes') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'checklist or files changed since the last checklist review'
    }

    It 'refuses files.json that fails its schema' {
        $repo = New-TestRepo
        $name = 'ap-schema'
        $bad = '{"primary":["README.md"],"test":"pwsh -NoProfile -Command true","changelog":false,"extra":1}'
        Enter-AwaitingApproval $repo $name -FilesJson $bad | Out-Null
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'yes') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'files.json failed its schema'
    }

    It 'refuses a bad primary path' {
        $repo = New-TestRepo
        $name = 'ap-primary'
        $files = '{"primary":["C:/abs.ps1"],"test":"pwsh -NoProfile -Command true","changelog":false}'
        Test-Json -Json $files -SchemaFile $script:FilesSchema | Should -BeTrue
        Enter-AwaitingApproval $repo $name -FilesJson $files | Out-Null
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'yes') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'bad primary path: C:/abs.ps1'
    }

    It 'refuses a guard path' {
        $repo = New-TestRepo
        $name = 'ap-guard'
        New-Item -ItemType Directory -Force (Join-Path $repo 'skills/delegate') | Out-Null
        Set-Content -LiteralPath (Join-Path $repo 'skills/delegate/models.json') -Value '{}' -NoNewline
        $files = '{"primary":["skills/delegate/models.json"],"test":"pwsh -NoProfile -Command true","changelog":false}'
        Enter-AwaitingApproval $repo $name -FilesJson $files | Out-Null
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'yes') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'guard path: skills/delegate/models.json'
    }

    It 'refuses an empty checklist title' {
        $repo = New-TestRepo
        $name = 'ap-empty'
        Enter-AwaitingApproval $repo $name -Checklist "#`n`n- item`n" | Out-Null
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'yes') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'checklist title is empty'
    }

    It 'refuses a missing checklist.md' {
        $repo = New-TestRepo
        $name = 'ap-nocheck'
        Enter-AwaitingApproval $repo $name | Out-Null
        Remove-Item -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/checklist.md") -Force
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'yes') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'checklist.md is missing'
    }

    It 'refuses a missing files.json' {
        $repo = New-TestRepo
        $name = 'ap-nofiles'
        Enter-AwaitingApproval $repo $name | Out-Null
        Remove-Item -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name/files.json") -Force
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'yes') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'files.json is missing'
    }

    It 'refuses when cycle.json is missing and does not create a folder' {
        $repo = New-TestRepo
        $name = 'ap-nocycle'
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'yes') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'cycle.json is missing or unreadable: ap-nocycle'
        Test-Path -LiteralPath (Join-Path $repo ".xagent/light-cycle/$name") | Should -BeFalse
    }

    It 'refuses while the cycle lock is held' {
        $repo = New-TestRepo
        $name = 'ap-lock'
        Enter-AwaitingApproval $repo $name | Out-Null
        $lock = Join-Path $repo ".xagent/light-cycle/$name/.lock"
        Enter-WorkLock -Path $lock -Busy 'x'
        try {
            $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', $name, '-Quote', 'yes') -WorkingDirectory $repo
            $r.ExitCode | Should -Be 1
            $r.Json.error | Should -BeExactly 'another session is working on this cycle'
        } finally {
            Exit-WorkLock -Path $lock
        }
    }
}

Describe 'light-cycle test' {
    BeforeAll {
        $script:SavedDelegateScript = $env:XAGENT_DELEGATE_SCRIPT
        $script:SavedFakeSandbox = $env:XAGENT_FAKE_SANDBOX
        $script:FakeDelegate = (Resolve-Path (Join-Path $PSScriptRoot '../../feature/tests/fixtures/fake-delegate.ps1')).Path
        $env:XAGENT_DELEGATE_SCRIPT = $script:FakeDelegate
    }
    AfterAll {
        if ($null -eq $script:SavedDelegateScript) {
            Remove-Item Env:XAGENT_DELEGATE_SCRIPT -ErrorAction SilentlyContinue
        } else {
            $env:XAGENT_DELEGATE_SCRIPT = $script:SavedDelegateScript
        }
        if ($null -eq $script:SavedFakeSandbox) {
            Remove-Item Env:XAGENT_FAKE_SANDBOX -ErrorAction SilentlyContinue
        } else {
            $env:XAGENT_FAKE_SANDBOX = $script:SavedFakeSandbox
        }
    }

    function script:Invoke-TestCommand {
        param([string]$Repo, [string]$Name)
        return Invoke-LightCycle @('test', '-Repo', $Repo, '-Name', $Name) -WorkingDirectory $Repo
    }

    function script:Enter-DiffReview {
        param(
            [string]$Repo,
            [string]$Name,
            [string]$FilesJson = '{"primary":["README.md"],"test":"pwsh -NoProfile -Command exit 0","changelog":false}'
        )
        Start-LightCycle $Repo $Name | Out-Null
        Write-ChecklistFiles -Repo $Repo -Name $Name -FilesJson $FilesJson
        $sum = New-FakeRun -Repo $Repo -TaskId "lc-$Name-c1" -Model $script:ReviewModel -ReviewText "Looks coherent.`nVERDICT: clean" -Role 'readiness'
        Invoke-Record $Repo $Name 'checklist-review' $sum | Out-Null
        Invoke-LightCycle @('approve', '-Repo', $Repo, '-Name', $Name, '-Quote', 'go') -WorkingDirectory $Repo | Out-Null
        $wt = New-WorkerTree $Repo $Name
        $tip = Add-WorktreeCommit $wt 'worker change'
        $wsum = New-FakeRun -Repo $Repo -TaskId "lc-$Name-w" -Model $script:WorkerModel -Worktree $wt -Profile 'code' -Role 'worker'
        $rec = Invoke-Record $Repo $Name 'worker' $wsum
        if ($rec.ExitCode -ne 0) { throw "worker record failed: $($rec.Raw)" }
        return [pscustomobject]@{ Repo = $Repo; Name = $Name; Worktree = $wt; Tip = $tip }
    }

    function script:Set-FakeSandboxMode {
        param([string]$Mode)
        if ([string]::IsNullOrWhiteSpace($Mode)) {
            Remove-Item Env:XAGENT_FAKE_SANDBOX -ErrorAction SilentlyContinue
        } else {
            $env:XAGENT_FAKE_SANDBOX = $Mode
        }
    }

    AfterEach {
        Set-FakeSandboxMode ''
    }

    It 'stores a passing run and stays in diff-review' {
        $repo = New-TestRepo
        $ctx = Enter-DiffReview $repo 'tst-pass'
        $r = Invoke-TestCommand $repo 'tst-pass'
        $r.ExitCode | Should -Be 0
        $r.Json.ok | Should -BeTrue
        $r.Json.phase | Should -Be 'diff-review'
        $r.Json.status | Should -Be 'ran'
        $r.Json.exitCode | Should -Be 0
        $r.Json.passed | Should -BeTrue
        $r.Json.commit | Should -Be $ctx.Tip
        $cycle = Read-TestCycle $repo 'tst-pass'
        $cycle.tests.Count | Should -Be 1
        $cycle.tests[0].status | Should -Be 'ran'
        $cycle.tests[0].exitCode | Should -Be 0
        $cycle.counters.tests | Should -Be 1
    }

    It 'stores a failing run and moves to executing' {
        $repo = New-TestRepo
        $files = '{"primary":["README.md"],"test":"pwsh -NoProfile -Command exit 1","changelog":false}'
        Enter-DiffReview $repo 'tst-fail' -FilesJson $files | Out-Null
        $r = Invoke-TestCommand $repo 'tst-fail'
        $r.ExitCode | Should -Be 0
        $r.Json.passed | Should -BeFalse
        $r.Json.phase | Should -Be 'executing'
        $r.Json.status | Should -Be 'ran'
        $r.Json.exitCode | Should -Be 1
        (Read-TestCycle $repo 'tst-fail').phase | Should -Be 'executing'
    }

    It 'stores timeout and moves to executing' {
        $repo = New-TestRepo
        Enter-DiffReview $repo 'tst-tmo' | Out-Null
        Set-FakeSandboxMode 'timeout'
        $r = Invoke-TestCommand $repo 'tst-tmo'
        $r.ExitCode | Should -Be 0
        $r.Json.passed | Should -BeFalse
        $r.Json.phase | Should -Be 'executing'
        $r.Json.status | Should -Be 'timeout'
        $r.Json.PSObject.Properties.Name | Should -Contain 'exitCode'
        $r.Json.exitCode | Should -Be $null
        $entry = (Read-TestCycle $repo 'tst-tmo').tests[0]
        $entry.status | Should -Be 'timeout'
        $entry.exitCode | Should -Be $null
    }

    It 'stops when test fails and worker runs are exhausted' {
        $repo = New-TestRepo
        $files = '{"primary":["README.md"],"test":"pwsh -NoProfile -Command exit 1","changelog":false}'
        Enter-DiffReview $repo 'tst-stop' -FilesJson $files | Out-Null
        $cycle = Read-TestCycle $repo 'tst-stop'
        $cycle.counters.workerRuns = 3
        Write-CycleFixture -Repo $repo -CycleName 'tst-stop' -Cycle $cycle
        $r = Invoke-TestCommand $repo 'tst-stop'
        $r.ExitCode | Should -Be 0
        $r.Json.phase | Should -Be 'stopped'
        $stopped = Read-TestCycle $repo 'tst-stop'
        $stopped.stop.reason | Should -BeExactly 'test failed and worker runs exhausted'
    }

    It 'refuses environment-missing without storing a result' {
        $repo = New-TestRepo
        Enter-DiffReview $repo 'tst-env' | Out-Null
        Set-FakeSandboxMode 'environment-missing'
        $r = Invoke-TestCommand $repo 'tst-env'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'environment-missing'
        $r.Json.proposal.text | Should -Be 'fake'
        (Read-TestCycle $repo 'tst-env').tests.Count | Should -Be 0
        (Read-TestCycle $repo 'tst-env').phase | Should -Be 'diff-review'
    }

    It 'refuses sandbox error without storing' {
        $repo = New-TestRepo
        Enter-DiffReview $repo 'tst-err' | Out-Null
        Set-FakeSandboxMode 'error'
        $r = Invoke-TestCommand $repo 'tst-err'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'sandbox: fake'
        (Read-TestCycle $repo 'tst-err').tests.Count | Should -Be 0
    }

    It 'refuses slot-busy without storing' {
        $repo = New-TestRepo
        Enter-DiffReview $repo 'tst-slot' | Out-Null
        Set-FakeSandboxMode 'slot-busy'
        $r = Invoke-TestCommand $repo 'tst-slot'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'sandbox: no free slot (both slots busy)'
    }

    It 'refuses when delegate prints no JSON' {
        $repo = New-TestRepo
        Enter-DiffReview $repo 'tst-nj' | Out-Null
        Set-FakeSandboxMode 'nojson'
        $r = Invoke-TestCommand $repo 'tst-nj'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'sandbox: delegate.ps1 printed no JSON'
    }

    It 'passes sandbox args without Feature and with 900s timeout' {
        $repo = New-TestRepo
        $ctx = Enter-DiffReview $repo 'tst-args'
        $argsFile = Join-Path (Split-Path -Path $ctx.Worktree -Parent) 'fake-delegate-args.txt'
        if (Test-Path -LiteralPath $argsFile) { Remove-Item -LiteralPath $argsFile -Force }
        Invoke-TestCommand $repo 'tst-args' | Out-Null
        $text = Get-Content -LiteralPath $argsFile -Raw
        $wtEsc = [regex]::Escape($ctx.Worktree)
        $text | Should -Match '-SandboxRun'
        $text | Should -Match "-Worktree $wtEsc"
        $text | Should -Match '-TimeoutSec 900'
        $text | Should -Not -Match '-Feature'
    }

    It 'refuses the wrong phase' {
        $repo = New-TestRepo
        $name = 'tst-phase'
        Start-LightCycle $repo $name | Out-Null
        Set-CyclePhase -Repo $repo -Name $name -Phase 'executing'
        $r = Invoke-TestCommand $repo $name
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'test is not allowed in phase executing'
    }

    It 'refuses a missing worker worktree' {
        $repo = New-TestRepo
        $name = 'tst-nowt'
        Start-LightCycle $repo $name | Out-Null
        Set-CyclePhase -Repo $repo -Name $name -Phase 'diff-review' -Counters @{ checklistReviews = 1; workerRuns = 1; diffReviews = 0; tests = 0 }
        $r = Invoke-TestCommand $repo $name
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'worker worktree is missing'
    }

    It 'refuses a dirty worker worktree' {
        $repo = New-TestRepo
        $ctx = Enter-DiffReview $repo 'tst-dirty'
        Set-Content -LiteralPath (Join-Path $ctx.Worktree 'dirty.txt') -Value 'x' -NoNewline
        $r = Invoke-TestCommand $repo 'tst-dirty'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'worker worktree dirty'
    }

    It 'refuses when worktree is not at the fix tip' {
        $repo = New-TestRepo
        $ctx = Enter-DiffReview $repo 'tst-tip'
        Add-WorktreeCommit $ctx.Worktree 'extra' | Out-Null
        $r = Invoke-TestCommand $repo 'tst-tip'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'worker worktree is not at the fix/tst-tip tip'
    }

    It 'refuses when a result for the tip already exists' {
        $repo = New-TestRepo
        $ctx = Enter-DiffReview $repo 'tst-dup'
        $cycle = Read-TestCycle $repo 'tst-dup'
        $cycle.tests = @(@{
            commit   = $ctx.Tip
            status   = 'ran'
            exitCode = 0
            at       = '2026-12-09T12:00:00Z'
        })
        Write-CycleFixture -Repo $repo -CycleName 'tst-dup' -Cycle $cycle
        $r = Invoke-TestCommand $repo 'tst-dup'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly "a test result for $($ctx.Tip) already exists"
    }

    It 'refuses a missing files.json' {
        $repo = New-TestRepo
        Enter-DiffReview $repo 'tst-nofile' | Out-Null
        Remove-Item -LiteralPath (Join-Path $repo '.xagent/light-cycle/tst-nofile/files.json') -Force
        $r = Invoke-TestCommand $repo 'tst-nofile'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'files.json is missing'
    }

    It 'refuses files.json that fails its schema' {
        $repo = New-TestRepo
        Enter-DiffReview $repo 'tst-schema' | Out-Null
        Set-Content -LiteralPath (Join-Path $repo '.xagent/light-cycle/tst-schema/files.json') -Value '{"primary":["README.md"],"test":"x","changelog":false,"extra":1}' -NoNewline -Encoding utf8NoBOM
        $r = Invoke-TestCommand $repo 'tst-schema'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'files.json failed its schema'
    }

    It 'refuses corrupt files.json' {
        $repo = New-TestRepo
        Enter-DiffReview $repo 'tst-badjson' | Out-Null
        Set-Content -LiteralPath (Join-Path $repo '.xagent/light-cycle/tst-badjson/files.json') -Value '{not json' -NoNewline -Encoding utf8NoBOM
        $r = Invoke-TestCommand $repo 'tst-badjson'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'files.json failed its schema'
    }

    It 'refuses an empty test command in files.json' {
        $repo = New-TestRepo
        Enter-DiffReview $repo 'tst-emptycmd' -FilesJson '{"primary":["README.md"],"test":"   ","changelog":false}' | Out-Null
        $r = Invoke-TestCommand $repo 'tst-emptycmd'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'files.json test command is empty'
    }

    It 'refuses a missing delegate script' {
        $repo = New-TestRepo
        Enter-DiffReview $repo 'tst-nodeleg' | Out-Null
        $saved = $env:XAGENT_DELEGATE_SCRIPT
        $missing = [IO.Path]::GetFullPath((Join-Path $TestDrive 'no-delegate.ps1'))
        $env:XAGENT_DELEGATE_SCRIPT = $missing
        try {
            $r = Invoke-TestCommand $repo 'tst-nodeleg'
            $r.ExitCode | Should -Be 1
            $r.Json.error | Should -BeExactly "delegate.ps1 not found: $missing"
        } finally {
            $env:XAGENT_DELEGATE_SCRIPT = $saved
        }
    }

    It 'refuses an invalid cycle name' {
        $repo = New-TestRepo
        $r = Invoke-LightCycle @('test', '-Repo', $repo, '-Name', 'Bad_Name') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'invalid cycle name'
    }

    It 'refuses when cycle.json is missing' {
        $repo = New-TestRepo
        $r = Invoke-TestCommand $repo 'tst-nocycle'
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'cycle.json is missing or unreadable: tst-nocycle'
        Test-Path -LiteralPath (Join-Path $repo '.xagent/light-cycle/tst-nocycle') | Should -BeFalse
    }

    It 'refuses while the cycle lock is held' {
        $repo = New-TestRepo
        Enter-DiffReview $repo 'tst-lock' | Out-Null
        $lock = Join-Path $repo '.xagent/light-cycle/tst-lock/.lock'
        Enter-WorkLock -Path $lock -Busy 'x'
        try {
            $r = Invoke-TestCommand $repo 'tst-lock'
            $r.ExitCode | Should -Be 1
            $r.Json.error | Should -BeExactly 'another session is working on this cycle'
        } finally {
            Exit-WorkLock -Path $lock
        }
    }
}