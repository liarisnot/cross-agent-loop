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