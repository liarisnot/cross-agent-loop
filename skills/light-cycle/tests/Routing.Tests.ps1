BeforeAll {
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path

    $readDescription = {
        param([string]$SkillName)
        $skillPath = Join-Path $script:RepoRoot "skills/$SkillName/SKILL.md"
        $raw = Get-Content -Raw -LiteralPath $skillPath
        if ($raw -notmatch '(?s)\A---\s*\r?\n(.*?)\r?\n---') {
            throw "No frontmatter in $skillPath"
        }
        $block = $Matches[1]
        if ($block -notmatch '(?m)^description:\s*(.+)$') {
            throw "No description in $skillPath"
        }
        $value = $Matches[1].Trim()
        if ($value.StartsWith('"') -and $value.EndsWith('"')) {
            $value = $value.Substring(1, $value.Length - 2)
        }
        return $value
    }

    $script:Descriptions = @{
        'light-cycle' = & $readDescription 'light-cycle'
        'feature'     = & $readDescription 'feature'
        'brainstorm'  = & $readDescription 'brainstorm'
    }

    $script:LightDir = Join-Path $script:RepoRoot 'skills/light-cycle'
    $script:TemplatesDir = Join-Path $script:LightDir 'templates'
    $script:SkillPath = Join-Path $script:LightDir 'SKILL.md'
    $script:SkillText = Get-Content -Raw -LiteralPath $script:SkillPath
}

Describe 'routing fire' {
    $phraseTable = @(
        @{ Phrase = 'small fix: X'; Owner = 'light-cycle' }
        @{ Phrase = 'fix X with a light cycle'; Owner = 'light-cycle' }
        @{ Phrase = 'light cycle for X'; Owner = 'light-cycle' }
        @{ Phrase = 'design a feature for X'; Owner = 'feature' }
        @{ Phrase = "let's brainstorm X"; Owner = 'brainstorm' }
        @{ Phrase = 'deliver <branch>'; Owner = 'feature' }
    )

    It 'has non-empty descriptions for fire index checks' {
        foreach ($skill in $script:Descriptions.Keys) {
            $script:Descriptions[$skill] | Should -Not -BeNullOrEmpty
        }
    }

    It 'fires <Phrase> on <Owner>' -ForEach $phraseTable {
        $description = $script:Descriptions[$_.Owner]
        $description | Should -Not -BeNullOrEmpty
        $dni = $description.IndexOf('Do not fire on', [System.StringComparison]::OrdinalIgnoreCase)
        $dni | Should -BeGreaterOrEqual 0
        $pi = $description.IndexOf($_.Phrase, [System.StringComparison]::OrdinalIgnoreCase)
        $pi | Should -BeGreaterOrEqual 0
        $pi | Should -BeLessThan $dni
    }
}

Describe 'routing exclusions' {
    $phraseTable = @(
        @{ Phrase = 'small fix: X'; Owner = 'light-cycle' }
        @{ Phrase = 'fix X with a light cycle'; Owner = 'light-cycle' }
        @{ Phrase = 'light cycle for X'; Owner = 'light-cycle' }
        @{ Phrase = 'design a feature for X'; Owner = 'feature' }
        @{ Phrase = "let's brainstorm X"; Owner = 'brainstorm' }
        @{ Phrase = 'deliver <branch>'; Owner = 'feature' }
    )

    $exclusionCases = @(
        foreach ($row in $phraseTable) {
            foreach ($skill in @('light-cycle', 'feature', 'brainstorm')) {
                if ($skill -ne $row.Owner) {
                    [PSCustomObject]@{
                        Phrase = $row.Phrase
                        Skill  = $skill
                    }
                }
            }
        }
    )

    It 'excludes <Phrase> from <Skill> description' -ForEach $exclusionCases {
        $description = $script:Descriptions[$_.Skill]
        $pi = $description.IndexOf($_.Phrase, [System.StringComparison]::OrdinalIgnoreCase)
        if ($pi -lt 0) {
            return
        }
        $dni = $description.IndexOf('Do not fire on', [System.StringComparison]::OrdinalIgnoreCase)
        $dni | Should -BeGreaterOrEqual 0
        $pi | Should -BeGreaterThan $dni
    }

    It 'lists small fix: X in feature and brainstorm descriptions' {
        $script:Descriptions['feature'] | Should -Match 'small fix: X'
        $script:Descriptions['brainstorm'] | Should -Match 'small fix: X'
    }
}

Describe 'routing skill text' {
    BeforeAll {
        $script:FeatureSkillPath = Join-Path $script:RepoRoot 'skills/feature/SKILL.md'
        $script:FeatureSkillText = Get-Content -Raw -LiteralPath $script:FeatureSkillPath
        $script:BrainstormSkillText = Get-Content -Raw -LiteralPath (Join-Path $script:RepoRoot 'skills/brainstorm/SKILL.md')
        $script:DesignStageText = Get-Content -Raw -LiteralPath (Join-Path $script:RepoRoot 'skills/feature/stages/design.md')
        $script:SignoffStageText = Get-Content -Raw -LiteralPath (Join-Path $script:RepoRoot 'skills/feature/stages/signoff.md')
    }

    It 'feature SKILL.md must-not-fire row names small fix for light-cycle' {
        $mustNotFire = ($script:FeatureSkillText -split "`r?`n" | Where-Object {
                $_.Contains('**Must not fire:**') -and $_.StartsWith('|')
            } | Select-Object -First 1)
        $mustNotFire | Should -Match 'small fix: X'
        $mustNotFire | Should -Match '\(that is the light-cycle skill\)'
    }

    It 'feature SKILL.md documents open-cycle refusal handling' {
        $script:FeatureSkillText | Should -Match 'a light cycle is open'
        $script:FeatureSkillText | Should -Match 'light-cycle\.ps1 status'
        $script:FeatureSkillText | Should -Match 'workerWorktree'
    }

    It 'design.md lists new refusals for work lock and open cycle' {
        $script:DesignStageText | Should -Match 'when a light cycle is open \(follow the router note in SKILL\.md\)'
        $script:DesignStageText | Should -Match 'another session is working in this repo'
    }

    It 'signoff.md lists finish refusals for work lock and open cycle' {
        $script:SignoffStageText | Should -Match 'when a light cycle is open \(follow the router note in SKILL\.md\)'
        $script:SignoffStageText | Should -Match 'another session is working in this repo'
    }

    It 'brainstorm SKILL.md documents route lines and light-cycle handoff' {
        $script:BrainstormSkillText | Should -Match 'Route: light cycle'
        $script:BrainstormSkillText | Should -Match 'Route: feature — '
        $script:BrainstormSkillText | Should -Match 'fix it as a light cycle'
    }
}

Describe 'light-cycle texts' {
    It 'has checklist-review, worker, and diff-review templates' {
        @('checklist-review.md', 'worker.md', 'diff-review.md') | ForEach-Object {
            Test-Path -LiteralPath (Join-Path $script:TemplatesDir $_) | Should -Be $true
        }
    }

    It 'checklist-review.md names the round placeholder' {
        $t = Get-Content -Raw -LiteralPath (Join-Path $script:TemplatesDir 'checklist-review.md')
        $t | Should -Match '\{\{ROUND\}\}'
    }

    It 'worker.md says not to commit and to write result.json' {
        $t = Get-Content -Raw -LiteralPath (Join-Path $script:TemplatesDir 'worker.md')
        $t | Should -Match '\.xagent/result\.json'
        $t | Should -Match 'Do not commit'
    }

    It 'diff-review.md asks for the D8 item table' {
        $t = Get-Content -Raw -LiteralPath (Join-Path $script:TemplatesDir 'diff-review.md')
        $t | Should -Match 'done'
        $t | Should -Match 'missing'
        $t | Should -Match 'extra'
    }

    It 'SKILL.md names start, record, approve, test, merge, stop, and status' {
        foreach ($cmd in @('start', 'record', 'approve', 'test', 'merge', 'stop', 'status')) {
            $script:SkillText | Should -Match $cmd
        }
    }

    It 'SKILL.md documents checklist review on target' {
        $script:SkillText | Should -Match '-Base <target>'
    }

    It 'SKILL.md documents worker and diff review on fix branch' {
        $script:SkillText | Should -Match '-Base fix/<name>'
    }

    It 'SKILL.md documents worker timeout' {
        $script:SkillText | Should -Match '-TimeoutSec 1200'
    }

    It 'SKILL.md documents checklist persona and standard' {
        $script:SkillText | Should -Match '-Persona implementation_readiness -Standard light-checklist-standard.md'
    }

    It 'SKILL.md documents diff persona and standard' {
        $script:SkillText | Should -Match '-Persona codebase_details -Standard light-diff-standard.md'
    }

    It 'SKILL.md documents approve quote' {
        $script:SkillText | Should -Match '-Quote'
    }

    It 'SKILL.md forbids -Feature, -Agent, and -Model except on never/no lines' {
        $lines = Get-Content -LiteralPath $script:SkillPath
        foreach ($line in $lines) {
            if ($line -match '-(Feature|Agent|Model)\s') {
                $line | Should -Match '(?i)never|no '
            }
        }
    }
}