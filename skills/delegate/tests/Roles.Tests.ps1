#Requires -Modules @{ModuleName='Pester';ModuleVersion='5.5'}

BeforeAll {
    $script:ModulePath = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/Roles.psm1')).Path
    Import-Module $script:ModulePath -Force

    function New-RolesV2Fixture {
        param([string]$Dir)
        $fixture = @{
            version               = 2
            agents                = @{
                agy = @{
                    enabled              = $true
                    fiveHourFloorPercent = 5
                    weeklyFloorPercent   = 5
                }
            }
            roles                 = @{
                'worker'      = @(
                    @{ agent = 'cursor'; model = 'composer-2.5' }
                )
                'worker-hard' = @(
                    @{ agent = 'cursor'; model = 'grok-4.7-high' }
                )
                'preflight'   = @(
                    @{ agent = 'cursor'; model = 'composer-2.5' }
                )
                'readiness'   = @(
                    @{ agent = 'cursor'; model = 'deepseek-v41-flash-1017-medium' }
                    @{ agent = 'cursor'; model = 'glm-5.2-high' }
                )
                'judge-a'     = @(
                    @{ agent = 'cursor'; model = 'grok-4.7-medium' }
                    @{ agent = 'cursor'; model = 'glm-5.2-high' }
                )
                'judge-b'     = @(
                    @{ agent = 'cursor'; model = 'glm-5.2-high' }
                    @{ agent = 'cursor'; model = 'grok-4.7-medium' }
                )
                'judge-c'     = @(
                    @{ agent = 'agy'; model = 'gemini-4-neon-medium' }
                    @{ agent = 'cursor'; model = 'glm-5.2-high' }
                )
                'council-a'   = @(
                    @{ agent = 'cursor'; model = 'grok-4.7-high' }
                )
                'council-b'   = @(
                    @{ agent = 'cursor'; model = 'glm-5.2-high' }
                )
                'council-c'   = @(
                    @{ agent = 'agy'; model = 'gemini-4-neon-high' }
                    @{ agent = 'cursor'; model = 'deepseek-v41-flash-1017-medium' }
                )
                'drift'       = @(
                    @{ agent = 'cursor'; model = 'grok-4.7-medium' }
                    @{ agent = 'cursor'; model = 'glm-5.2-high' }
                )
            }
            profiles              = @{
                code      = @{ readOnly = $false; role = 'worker' }
                'code-hard' = @{ readOnly = $false; role = 'worker-hard' }
                review    = @{ readOnly = $true }
                council   = @{ readOnly = $true }
            }
            lenses                = @{
                comprehension              = 'preflight'
                implementation_readiness   = 'readiness'
                zoom_out                   = 'judge-a'
                structural                 = 'judge-a'
                codebase_details           = 'judge-c'
                inventive_catalyst         = 'judge-b'
                design_critic              = 'judge-c'
                style                      = 'judge-b'
                drift_report               = 'drift'
            }
            council               = @{
                a = 'council-a'
                b = 'council-b'
                c = 'council-c'
            }
            blockedModelPatterns  = @('claude', '^auto$')
        }
        $path = Join-Path $Dir 'models.json'
        $json = $fixture | ConvertTo-Json -Depth 8 -Compress
        [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false))
        return $path
    }

    function New-RolesV1Fixture {
        param([string]$Dir)
        $path = Join-Path $Dir 'models-v1.json'
        $json = (@{ version = 1; profiles = @{ code = @{ model = 'x' } } }) | ConvertTo-Json -Depth 4 -Compress
        [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false))
        return $path
    }

    $script:FixtureDir = Join-Path $TestDrive 'roles-fixture'
    New-Item -ItemType Directory -Force -Path $script:FixtureDir | Out-Null
    $script:FixturePath = New-RolesV2Fixture -Dir $script:FixtureDir
    $script:Config = Read-ModelsConfig -Path $script:FixturePath
    $script:SavedModelsPath = $env:XAGENT_MODELS_PATH
}

AfterAll {
    Remove-Module Roles -Force -ErrorAction SilentlyContinue
    if ($null -eq $script:SavedModelsPath) {
        Remove-Item Env:XAGENT_MODELS_PATH -ErrorAction SilentlyContinue
    } else {
        $env:XAGENT_MODELS_PATH = $script:SavedModelsPath
    }
}

Describe 'Read-ModelsConfig' {
    It 'reads version 2 fixture' {
        $cfg = Read-ModelsConfig -Path $script:FixturePath
        $cfg.version | Should -Be 2
        $cfg.roles['worker'].Count | Should -Be 1
    }

    It 'refuses version 1' {
        $v1 = New-RolesV1Fixture -Dir $script:FixtureDir
        { Read-ModelsConfig -Path $v1 } | Should -Throw 'models.json: version 2 required; see docs/designs/model-roles.md D1'
    }

    It 'honours XAGENT_MODELS_PATH when -Path is omitted' {
        $altDir = Join-Path $TestDrive 'roles-env'
        New-Item -ItemType Directory -Force -Path $altDir | Out-Null
        $altPath = New-RolesV2Fixture -Dir $altDir
        $env:XAGENT_MODELS_PATH = $altPath
        $cfg = Read-ModelsConfig
        $cfg.version | Should -Be 2
        $cfg.roles['council-a'][0].model | Should -Be 'grok-4.7-high'
    }
}

Describe 'Resolve-RoleCandidates' {
    It 'returns all candidates from default -From 1' {
        $c = Resolve-RoleCandidates -Config $script:Config -Role 'readiness'
        $c.Count | Should -Be 2
        $c[0].agent | Should -Be 'cursor'
        $c[0].model | Should -Be 'deepseek-v41-flash-1017-medium'
        $c[0].index | Should -Be 1
        $c[1].index | Should -Be 2
    }

    It 'returns from -From 2 to the end' {
        $c = Resolve-RoleCandidates -Config $script:Config -Role 'judge-c' -From 2
        $c.Count | Should -Be 1
        $c[0].model | Should -Be 'glm-5.2-high'
        $c[0].index | Should -Be 2
    }

    It 'returns a single candidate for -From 1 on a one-candidate role' {
        $c = Resolve-RoleCandidates -Config $script:Config -Role 'council-a'
        $c.Count | Should -Be 1
        $c[0].model | Should -Be 'grok-4.7-high'
    }

    It 'throws on unknown role' {
        { Resolve-RoleCandidates -Config $script:Config -Role 'no-such-role' } | Should -Throw "models.json: unknown role 'no-such-role'"
    }

    It 'throws when -From is below 1' {
        { Resolve-RoleCandidates -Config $script:Config -Role 'worker' -From 0 } | Should -Throw "models.json: -From must be at least 1 for role 'worker'"
    }

    It 'throws when -From exceeds count including -From 2 on one-candidate role' {
        { Resolve-RoleCandidates -Config $script:Config -Role 'council-a' -From 2 } | Should -Throw "models.json: -From 2 exceeds candidate count for role 'council-a'"
        { Resolve-RoleCandidates -Config $script:Config -Role 'worker' -From 3 } | Should -Throw "models.json: -From 3 exceeds candidate count for role 'worker'"
    }

    It 'throws when role has no candidates' {
        $empty = $script:Config.Clone()
        $empty['roles'] = $empty['roles'].Clone()
        $empty['roles']['empty-role'] = @()
        { Resolve-RoleCandidates -Config $empty -Role 'empty-role' } | Should -Throw "models.json: role 'empty-role' has no candidates"
    }
}

Describe 'Get-DefaultRole' {
    It 'explicit -Role wins over profile' {
        Get-DefaultRole -Config $script:Config -Profile 'code' -Role 'drift' | Should -Be 'drift'
    }

    It 'maps code and code-hard profiles to worker roles' {
        Get-DefaultRole -Config $script:Config -Profile 'code' | Should -Be 'worker'
        Get-DefaultRole -Config $script:Config -Profile 'code-hard' | Should -Be 'worker-hard'
    }

    It 'maps review personas through lenses' {
        Get-DefaultRole -Config $script:Config -Profile 'review' -Persona 'design_critic' | Should -Be 'judge-c'
        Get-DefaultRole -Config $script:Config -Profile 'review' -Persona 'zoom_out' | Should -Be 'judge-a'
    }

    It 'maps council -Seat a to council-a' {
        Get-DefaultRole -Config $script:Config -Profile 'council' -Seat 'a' | Should -Be 'council-a'
    }

    It 'throws on unknown profile' {
        { Get-DefaultRole -Config $script:Config -Profile 'nope' } | Should -Throw "models.json: unknown profile 'nope'"
    }

    It 'throws when council without -Seat' {
        { Get-DefaultRole -Config $script:Config -Profile 'council' } | Should -Throw 'models.json: profile council requires -Seat'
    }

    It 'throws on unknown council seat' {
        { Get-DefaultRole -Config $script:Config -Profile 'council' -Seat 'z' } | Should -Throw "models.json: unknown council seat 'z'"
    }

    It 'throws on unknown review persona' {
        { Get-DefaultRole -Config $script:Config -Profile 'review' -Persona 'missing_lens' } | Should -Throw "models.json: unknown review persona 'missing_lens'"
    }
}

Describe 'Test-ModelBlocked' {
    It 'blocks claude-opus-5-5-high and auto' {
        Test-ModelBlocked -Config $script:Config -Model 'claude-opus-5-5-high' | Should -Be $true
        Test-ModelBlocked -Config $script:Config -Model 'auto' | Should -Be $true
    }

    It 'does not block gemini-4-neon-medium' {
        Test-ModelBlocked -Config $script:Config -Model 'gemini-4-neon-medium' | Should -Be $false
    }
}

Describe 'Test-AgyAllowedForProfile' {
    It 'is false for write profiles' {
        Test-AgyAllowedForProfile -Config $script:Config -Profile 'code' | Should -Be $false
        Test-AgyAllowedForProfile -Config $script:Config -Profile 'code-hard' | Should -Be $false
    }

    It 'is true for read-only profiles' {
        Test-AgyAllowedForProfile -Config $script:Config -Profile 'review' | Should -Be $true
        Test-AgyAllowedForProfile -Config $script:Config -Profile 'council' | Should -Be $true
    }
}

Describe 'Get-RoleFamily' {
    It 'returns the prefix before the first hyphen' {
        Get-RoleFamily -Model 'grok-4.7-high' | Should -Be 'grok'
        Get-RoleFamily -Model 'gemini-4-neon-medium' | Should -Be 'gemini'
        Get-RoleFamily -Model 'composer' | Should -Be 'composer'
    }
}

Describe 'Get-AgentEnabled' {
    It 'cursor is always enabled' {
        Get-AgentEnabled -Config $script:Config -Agent 'cursor' | Should -Be $true
    }

    It 'agy is enabled when agents.agy.enabled is true' {
        Get-AgentEnabled -Config $script:Config -Agent 'agy' | Should -Be $true
    }

    It 'agy is disabled when agents.agy is missing' {
        $noAgy = $script:Config.Clone()
        $noAgy.Remove('agents')
        Get-AgentEnabled -Config $noAgy -Agent 'agy' | Should -Be $false
    }

    It 'agy is disabled when enabled property is missing' {
        $noFlag = $script:Config.Clone()
        $agents = @{ agy = @{ fiveHourFloorPercent = 5 } }
        $noFlag['agents'] = $agents
        Get-AgentEnabled -Config $noFlag -Agent 'agy' | Should -Be $false
    }

    It 'agy is disabled when enabled is false' {
        $off = $script:Config.Clone()
        $off['agents'] = @{ agy = @{ enabled = $false } }
        Get-AgentEnabled -Config $off -Agent 'agy' | Should -Be $false
    }
}