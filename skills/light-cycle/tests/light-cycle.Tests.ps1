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
            [string]$BaseSha,
            [string]$Worktree,
            [string]$SessionId
        )
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $runDir = Join-Path $Repo '.xagent' 'runs' $TaskId
        New-Item -ItemType Directory -Force -Path $runDir | Out-Null
        $promptName = "$stamp-$Agent.prompt.txt"
        Set-Content -LiteralPath (Join-Path $runDir $promptName) -Value 'prompt' -NoNewline
        $reviewPath = $null
        if ($ReviewText) {
            $reviewName = "$stamp-$Agent.review.md"
            $reviewPath = Join-Path $runDir $reviewName
            Set-Content -LiteralPath $reviewPath -Value $ReviewText -NoNewline
        }
        if (-not $BaseSha) {
            $BaseSha = @(& git -C $Repo rev-parse main)[0]
        }
        $repoFull = ([IO.Path]::GetFullPath($Repo)).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
        $ts = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss')
        $rec = [ordered]@{
            ts      = $ts
            repo    = $repoFull
            taskId  = $TaskId
            agent   = $Agent
            profile = $Profile
            model   = $Model
            role    = $Role
        }
        New-Item -ItemType Directory -Force -Path $script:TestLogDir | Out-Null
        Add-Content -LiteralPath (Join-Path $script:TestLogDir 'runs.jsonl') -Value ($rec | ConvertTo-Json -Compress)
        $sumDir = Join-Path $Repo '.xagent' 'light-cycle-summaries'
        New-Item -ItemType Directory -Force -Path $sumDir | Out-Null
        $summary = @{
            ok         = $Ok
            timedOut   = $false
            agent      = $Agent
            model      = $Model
            taskId     = $TaskId
            baseSha    = $BaseSha
            worktree   = $Worktree
            reviewFile = $reviewPath
            sessionId  = $SessionId
            error      = $null
        }
        $sumPath = Join-Path $sumDir "$TaskId.json"
        $summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $sumPath -Encoding utf8NoBOM
        return $sumPath
    }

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
}

Describe 'light-cycle stubs' {
    It 'record is not implemented' {
        $repo = New-TestRepo
        $r = Invoke-LightCycle @('record', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'not implemented: record'
    }

    It 'approve is not implemented' {
        $repo = New-TestRepo
        $r = Invoke-LightCycle @('approve', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'not implemented: approve'
    }

    It 'test is not implemented' {
        $repo = New-TestRepo
        $r = Invoke-LightCycle @('test', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'not implemented: test'
    }

    It 'merge is not implemented' {
        $repo = New-TestRepo
        $r = Invoke-LightCycle @('merge', '-Repo', $repo, '-Name', 'x') -WorkingDirectory $repo
        $r.ExitCode | Should -Be 1
        $r.Json.error | Should -BeExactly 'not implemented: merge'
    }
}