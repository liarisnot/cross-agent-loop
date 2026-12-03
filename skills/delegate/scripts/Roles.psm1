#Requires -Version 7.0
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-RolesDictValue {
    param($Object, [string]$Key)

    if ($null -eq $Object) { return $null }
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Key)) { return $Object[$Key] }
        return $null
    }
    $prop = $Object.PSObject.Properties[$Key]
    if ($null -eq $prop) { return $null }
    return $prop.Value
}

function Test-RolesDictHasKey {
    param($Object, [string]$Key)

    if ($null -eq $Object) { return $false }
    if ($Object -is [System.Collections.IDictionary]) { return $Object.Contains($Key) }
    return $null -ne $Object.PSObject.Properties[$Key]
}

function Get-RolesCandidateArray {
    param($List)

    if ($null -eq $List) { return @() }
    if ($List -is [string] -or $List -is [ValueType]) { return @() }
    if ($List.GetType().IsArray) {
        $items = [object[]]::new($List.Length)
        for ($j = 0; $j -lt $List.Length; $j++) { $items[$j] = $List[$j] }
        return $items
    }
    if ($List -is [System.Collections.IList] -and $List -isnot [System.Collections.IDictionary]) {
        $items = [object[]]::new($List.Count)
        for ($j = 0; $j -lt $List.Count; $j++) { $items[$j] = $List[$j] }
        return $items
    }
    if ((Test-RolesDictHasKey -Object $List -Key 'agent') -or (Test-RolesDictHasKey -Object $List -Key 'model')) {
        return @($List)
    }
    throw 'models.json: role candidate list is invalid'
}

function Read-ModelsConfig {
    [CmdletBinding()]
    param(
        [string]$Path
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        if (-not [string]::IsNullOrWhiteSpace($env:XAGENT_MODELS_PATH)) {
            $Path = $env:XAGENT_MODELS_PATH
        } else {
            $Path = Join-Path $PSScriptRoot '../models.json'
        }
    }

    $full = [IO.Path]::GetFullPath($Path)
    if (-not (Test-Path -LiteralPath $full)) {
        throw "models.json: file not found at $full"
    }

    $raw = [IO.File]::ReadAllText($full)
    try {
        $parsed = $raw | ConvertFrom-Json -AsHashtable -Depth 32
    } catch {
        throw "models.json: invalid JSON in $full"
    }
    if ($null -eq $parsed) {
        throw "models.json: invalid JSON in $full"
    }

    $version = Get-RolesDictValue -Object $parsed -Key 'version'
    if ($version -isnot [int] -and $version -isnot [long] -and $version -isnot [double]) {
        if ($version -is [string] -and $version -match '^\d+$') { $version = [int]$version }
        else { throw 'models.json: version 2 required; see docs/designs/model-roles.md D1' }
    }
    if ([int]$version -ne 2) {
        throw 'models.json: version 2 required; see docs/designs/model-roles.md D1'
    }

    return $parsed
}

function Resolve-RoleCandidates {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [Parameter(Mandatory)][string]$Role,
        [int]$From = 1
    )

    $roles = Get-RolesDictValue -Object $Config -Key 'roles'
    if ($null -eq $roles) {
        throw "models.json: unknown role '$Role'"
    }

    $list = $null
    if ($roles -is [System.Collections.IDictionary]) {
        if (-not $roles.Contains($Role)) {
            throw "models.json: unknown role '$Role'"
        }
        $list = $roles[$Role]
    } elseif (Test-RolesDictHasKey -Object $roles -Key $Role) {
        $list = Get-RolesDictValue -Object $roles -Key $Role
    } else {
        throw "models.json: unknown role '$Role'"
    }

    if ($null -eq $list) {
        throw "models.json: role '$Role' has no candidates"
    }
    $candidates = @(Get-RolesCandidateArray $list)
    if ($candidates.Count -eq 0) {
        throw "models.json: role '$Role' has no candidates"
    }

    if ($From -lt 1) {
        throw "models.json: -From must be at least 1 for role '$Role'"
    }
    if ($From -gt $candidates.Count) {
        throw "models.json: -From $From exceeds candidate count for role '$Role'"
    }

    $out = [System.Collections.Generic.List[object]]::new()
    for ($i = $From - 1; $i -lt $candidates.Count; $i++) {
        $entry = $candidates[$i]
        $agent = Get-RolesDictValue -Object $entry -Key 'agent'
        $model = Get-RolesDictValue -Object $entry -Key 'model'
        if ($agent -isnot [string] -or $model -isnot [string]) {
            throw "models.json: role '$Role' candidate $($i + 1) is missing agent or model"
        }
        $null = $out.Add([ordered]@{
                agent = $agent
                model = $model
                index = $i + 1
            })
    }
    return ,@($out.ToArray())
}

function Get-DefaultRole {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [Parameter(Mandatory)][string]$Profile,
        [string]$Persona,
        [string]$Seat,
        [string]$Role
    )

    if ($PSBoundParameters.ContainsKey('Role') -and -not [string]::IsNullOrWhiteSpace($Role)) {
        return $Role
    }

    $profiles = Get-RolesDictValue -Object $Config -Key 'profiles'
    if ($null -eq $profiles) {
        throw "models.json: unknown profile '$Profile'"
    }

    $prof = $null
    if ($profiles -is [System.Collections.IDictionary]) {
        if (-not $profiles.Contains($Profile)) {
            throw "models.json: unknown profile '$Profile'"
        }
        $prof = $profiles[$Profile]
    } elseif (Test-RolesDictHasKey -Object $profiles -Key $Profile) {
        $prof = Get-RolesDictValue -Object $profiles -Key $Profile
    } else {
        throw "models.json: unknown profile '$Profile'"
    }

    if ($null -eq $prof) {
        throw "models.json: unknown profile '$Profile'"
    }

    $profileRole = Get-RolesDictValue -Object $prof -Key 'role'
    if ($profileRole -is [string] -and -not [string]::IsNullOrWhiteSpace($profileRole)) {
        return $profileRole
    }

    if ($Profile -ceq 'review') {
        if ([string]::IsNullOrWhiteSpace($Persona)) {
            throw "models.json: profile review requires -Persona"
        }
        $lenses = Get-RolesDictValue -Object $Config -Key 'lenses'
        if ($null -eq $lenses) {
            throw "models.json: unknown review persona '$Persona'"
        }
        $mapped = $null
        if ($lenses -is [System.Collections.IDictionary]) {
            if (-not $lenses.Contains($Persona)) {
                throw "models.json: unknown review persona '$Persona'"
            }
            $mapped = $lenses[$Persona]
        } elseif (Test-RolesDictHasKey -Object $lenses -Key $Persona) {
            $mapped = Get-RolesDictValue -Object $lenses -Key $Persona
        } else {
            throw "models.json: unknown review persona '$Persona'"
        }
        if ($mapped -isnot [string] -or [string]::IsNullOrWhiteSpace($mapped)) {
            throw "models.json: unknown review persona '$Persona'"
        }
        return $mapped
    }

    if ($Profile -ceq 'council') {
        if ([string]::IsNullOrWhiteSpace($Seat)) {
            throw 'models.json: profile council requires -Seat'
        }
        $council = Get-RolesDictValue -Object $Config -Key 'council'
        if ($null -eq $council) {
            throw "models.json: unknown council seat '$Seat'"
        }
        $mapped = $null
        if ($council -is [System.Collections.IDictionary]) {
            if (-not $council.Contains($Seat)) {
                throw "models.json: unknown council seat '$Seat'"
            }
            $mapped = $council[$Seat]
        } elseif (Test-RolesDictHasKey -Object $council -Key $Seat) {
            $mapped = Get-RolesDictValue -Object $council -Key $Seat
        } else {
            throw "models.json: unknown council seat '$Seat'"
        }
        if ($mapped -isnot [string] -or [string]::IsNullOrWhiteSpace($mapped)) {
            throw "models.json: unknown council seat '$Seat'"
        }
        return $mapped
    }

    throw "models.json: profile '$Profile' has no default role"
}

function Test-ModelBlocked {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [Parameter(Mandatory)][string]$Model
    )

    $patterns = Get-RolesDictValue -Object $Config -Key 'blockedModelPatterns'
    if ($null -eq $patterns) { return $false }
    foreach ($pat in @($patterns)) {
        if ($pat -isnot [string] -or [string]::IsNullOrEmpty($pat)) { continue }
        if ($Model -imatch $pat) { return $true }
    }
    return $false
}

function Test-AgyAllowedForProfile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [Parameter(Mandatory)][string]$Profile
    )

    $profiles = Get-RolesDictValue -Object $Config -Key 'profiles'
    if ($null -eq $profiles) {
        throw "models.json: unknown profile '$Profile'"
    }

    $prof = $null
    if ($profiles -is [System.Collections.IDictionary]) {
        if (-not $profiles.Contains($Profile)) {
            throw "models.json: unknown profile '$Profile'"
        }
        $prof = $profiles[$Profile]
    } elseif (Test-RolesDictHasKey -Object $profiles -Key $Profile) {
        $prof = Get-RolesDictValue -Object $profiles -Key $Profile
    } else {
        throw "models.json: unknown profile '$Profile'"
    }

    if ($null -eq $prof) {
        throw "models.json: unknown profile '$Profile'"
    }

    $readOnly = Get-RolesDictValue -Object $prof -Key 'readOnly'
    if ($readOnly -is [bool]) { return $readOnly }
    return $false
}

function Get-RoleFamily {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Model
    )

    $dash = $Model.IndexOf('-')
    if ($dash -lt 0) { return $Model }
    return $Model.Substring(0, $dash)
}

function Get-AgentEnabled {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Config,
        [Parameter(Mandatory)][string]$Agent
    )

    if ($Agent -ceq 'cursor') { return $true }

    if ($Agent -ceq 'agy') {
        $agents = Get-RolesDictValue -Object $Config -Key 'agents'
        if ($null -eq $agents) { return $false }
        $agy = Get-RolesDictValue -Object $agents -Key 'agy'
        if ($null -eq $agy) { return $false }
        $enabled = Get-RolesDictValue -Object $agy -Key 'enabled'
        if ($enabled -is [bool]) { return $enabled }
        return $false
    }

    return $false
}

Export-ModuleMember -Function Read-ModelsConfig, Resolve-RoleCandidates, Get-DefaultRole, Test-ModelBlocked, Test-AgyAllowedForProfile, Get-RoleFamily, Get-AgentEnabled