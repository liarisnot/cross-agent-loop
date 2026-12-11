#Requires -Version 7.0
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

#region repository and git

function Invoke-GitRepo {
    param(
        [string]$Repository,
        [Parameter(ValueFromRemainingArguments)]
        [string[]]$GitArgs
    )
    $out = & git -C $Repository @GitArgs 2>&1
    if ($LASTEXITCODE -ne 0) { throw "git $($GitArgs -join ' '): $out" }
    return $out
}

# One cat-file --batch process per repository. A scope keeps it alive across a batch of reads.
$script:GitCatFileSessions = @{}
$script:GitCatFileDepth = 0

function Enter-GitCatFileScope {
    $script:GitCatFileDepth++
}

function Close-GitCatFileSessions {
    foreach ($key in @($script:GitCatFileSessions.Keys)) {
        $session = $script:GitCatFileSessions[$key]
        $script:GitCatFileSessions.Remove($key)
        try {
            if ($null -ne $session.Process -and -not $session.Process.HasExited) {
                try { $session.Input.Close() } catch { }
                $session.Process.Kill()
                [void]$session.Process.WaitForExit(2000)
            }
        } catch { }
        try { $session.Process.Dispose() } catch { }
    }
}

function Exit-GitCatFileScope {
    $script:GitCatFileDepth--
    if ($script:GitCatFileDepth -le 0) {
        $script:GitCatFileDepth = 0
        Close-GitCatFileSessions
    }
}

function Remove-GitCatFileSession {
    param([string]$Repository)
    $key = [IO.Path]::GetFullPath($Repository)
    if (-not $script:GitCatFileSessions.ContainsKey($key)) { return }
    $session = $script:GitCatFileSessions[$key]
    $script:GitCatFileSessions.Remove($key)
    try {
        if ($null -ne $session.Process -and -not $session.Process.HasExited) {
            $session.Process.Kill()
            [void]$session.Process.WaitForExit(2000)
        }
    } catch { }
}

function Get-GitCatFileSession {
    param([string]$Repository)
    $key = [IO.Path]::GetFullPath($Repository)
    if ($script:GitCatFileSessions.ContainsKey($key)) {
        $existing = $script:GitCatFileSessions[$key]
        if ($null -ne $existing.Process -and -not $existing.Process.HasExited) { return $existing }
        Remove-GitCatFileSession $Repository
    }
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = 'git'
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.StandardInputEncoding = [Text.UTF8Encoding]::new($false)
    [void]$psi.ArgumentList.Add('-C')
    [void]$psi.ArgumentList.Add($key)
    [void]$psi.ArgumentList.Add('cat-file')
    [void]$psi.ArgumentList.Add('--batch')
    $proc = [Diagnostics.Process]::Start($psi)
    $proc.StandardInput.NewLine = "`n"
    $session = @{
        Process = $proc
        Input   = $proc.StandardInput
        Stream  = $proc.StandardOutput.BaseStream
    }
    $script:GitCatFileSessions[$key] = $session
    return $session
}

function Read-GitCatFileLine {
    param($Stream)
    $buf = [System.Collections.Generic.List[byte]]::new()
    while ($true) {
        $b = $Stream.ReadByte()
        if ($b -lt 0) { throw 'git cat-file closed' }
        if ($b -eq 10) { break }
        if ($b -ne 13) { [void]$buf.Add([byte]$b) }
    }
    return [Text.Encoding]::UTF8.GetString($buf.ToArray())
}

function Read-GitCatFileTextOnce {
    param([string]$Repository, [string]$Object)
    $session = Get-GitCatFileSession $Repository
    $session.Input.WriteLine($Object)
    $session.Input.Flush()
    $header = Read-GitCatFileLine $session.Stream
    if ($header.EndsWith(' missing')) { return $null }
    if ($header -notmatch '^[0-9a-f]+ (blob|commit|tree|tag) (\d+)$') {
        throw "git cat-file --batch: $header"
    }
    $size = [int]$Matches[2]
    $buf = [byte[]]::new($size)
    $off = 0
    while ($off -lt $size) {
        $n = $session.Stream.Read($buf, $off, $size - $off)
        if ($n -le 0) { throw 'git cat-file truncated' }
        $off += $n
    }
    $lf = $session.Stream.ReadByte()
    if ($lf -ne 10 -and $lf -ge 0) { throw 'git cat-file missing trailer' }
    return [Text.Encoding]::UTF8.GetString($buf)
}

function Read-GitCatFileText {
    param([string]$Repository, [string]$Object)
    $single = ($script:GitCatFileDepth -eq 0)
    if ($single) { $script:GitCatFileDepth = 1 }
    try {
        try {
            return Read-GitCatFileTextOnce -Repository $Repository -Object $Object
        } catch {
            Remove-GitCatFileSession $Repository
            return Read-GitCatFileTextOnce -Repository $Repository -Object $Object
        }
    } finally {
        if ($single) {
            $script:GitCatFileDepth = 0
            Close-GitCatFileSessions
        }
    }
}

function Get-GitObjectLines {
    param([string]$Repository, [string]$Object)
    $text = Read-GitCatFileText -Repository $Repository -Object $Object
    if ([string]::IsNullOrEmpty($text)) { return @() }
    # String.Split, not -split with a negative count: a negative max-substring
    # count returns the text unchanged, so a trailing newline stayed on the line.
    $parts = @($text.Split([char]10))
    if ($parts.Length -gt 0 -and $parts[-1] -eq '') {
        if ($parts.Length -eq 1) { return @() }
        $parts = $parts[0..($parts.Length - 2)]
    }
    return @($parts)
}

function Resolve-Repository {
    param(
        [string]$Repo,
        [string]$Cwd
    )
    if ($Repo) {
        $full = ([IO.Path]::GetFullPath($Repo)).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
        $top = & git -C $full 'rev-parse' '--show-toplevel' 2>$null
        if ($LASTEXITCODE -eq 0 -and $top) {
            return $top.TrimEnd('/').Replace('/', [IO.Path]::DirectorySeparatorChar)
        }
        return $full
    }
    $cwdPath = if ($Cwd) { $Cwd } else { (Get-Location).Path }
    $top = @(Invoke-GitRepo $cwdPath 'rev-parse' '--show-toplevel')[0]
    return $top.TrimEnd('/').Replace('/', [IO.Path]::DirectorySeparatorChar)
}

function Ensure-XagentExclude([string]$Repository) {
    $commonDir = @(Invoke-GitRepo $Repository 'rev-parse' '--git-common-dir')[0]
    if (-not [IO.Path]::IsPathRooted($commonDir)) { $commonDir = Join-Path $Repository $commonDir }
    $exclude = Join-Path $commonDir 'info/exclude'
    New-Item -ItemType Directory -Force (Split-Path $exclude) | Out-Null
    if (-not (Test-Path -LiteralPath $exclude) -or -not (Select-String -LiteralPath $exclude -SimpleMatch '.xagent/' -Quiet)) {
        [IO.File]::AppendAllText($exclude, ".xagent/`n", [Text.UTF8Encoding]::new($false))
    }
}

function Test-TreeClean([string]$Repository) {
    $porcelain = @(Invoke-GitRepo $Repository 'status' '--porcelain' '--untracked-files=no')
    return (@($porcelain).Count -eq 0)
}

function Test-MergeBaseIsAncestor {
    param(
        [string]$Repository,
        [string]$Ancestor,
        [string]$Descendant = 'main'
    )
    & git -C $Repository show-ref --verify --quiet "refs/heads/$Descendant" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { return $null }
    & git -C $Repository merge-base --is-ancestor $Ancestor $Descendant 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) { return $true }
    if ($LASTEXITCODE -eq 1) { return $false }
    throw "git merge-base --is-ancestor $Ancestor $Descendant"
}

function Test-CommitIsAncestor {
    param(
        [string]$Repository,
        [string]$Ancestor,
        [string]$Descendant
    )
    & git -C $Repository rev-parse --verify --quiet "$Ancestor^{commit}" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { return $false }
    & git -C $Repository rev-parse --verify --quiet "$Descendant^{commit}" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { return $false }
    & git -C $Repository merge-base --is-ancestor $Ancestor $Descendant 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) { return $true }
    if ($LASTEXITCODE -eq 1) { return $false }
    throw "git merge-base --is-ancestor $Ancestor $Descendant"
}

#endregion

#region feature records

# One copy of feature.schema.json properties.base.pattern. Get-FeatureBase is the only reader of base.
$script:FeatureBasePattern = '^(?!main$)(?!feature/)(?!fix/)(?![./])(?!.*\.\.)(?!.*//)(?!.*/\.)(?!.*/$)(?!.*\.lock$)[A-Za-z0-9._/-]{1,100}$'

function Get-FeatureBranchNames([string]$Repository) {
    $lines = @(Invoke-GitRepo $Repository 'for-each-ref' '--format=%(refname:short)' 'refs/heads/feature/')
    return @($lines | ForEach-Object { if ($_ -match '^feature/(.+)$') { $Matches[1] } })
}

function Get-FeatureJsonFromRef {
    param([string]$Repository, [string]$Ref, [string]$FeatureName)
    $path = "docs/features/$FeatureName/feature.json"
    try {
        $text = Read-GitCatFileText -Repository $Repository -Object "${Ref}:$path"
        if ([string]::IsNullOrEmpty($text)) { return $null }
        return $text | ConvertFrom-Json
    } catch {
        return $null
    }
}

function Get-FeatureBase {
    param(
        [Parameter(Mandatory)]
        [object]$Feature
    )
    $prop = $Feature.PSObject.Properties['base']
    if ($null -eq $prop) { return 'main' }
    $value = $prop.Value
    if ($value -isnot [string] -or -not [regex]::IsMatch($value, $script:FeatureBasePattern)) {
        throw "invalid base $value"
    }
    return $value
}

function Get-RecordedBaseBranches {
    param([string]$Repository)

    Enter-GitCatFileScope
    try {
    $headNames = @(Invoke-GitRepo $Repository 'for-each-ref' '--format=%(refname:short)' 'refs/heads/')
    $candidateSet = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $hasMain = $false
    foreach ($name in $headNames) {
        if ($name -isnot [string] -or [string]::IsNullOrWhiteSpace($name)) { continue }
        if ($name -ceq 'main') { $hasMain = $true; continue }
        if ($name.StartsWith('feature/', [StringComparison]::Ordinal)) { continue }
        if ($name.StartsWith('fix/', [StringComparison]::Ordinal)) { continue }
        [void]$candidateSet.Add($name)
    }

    $recorded = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($featureName in @(Get-FeatureBranchNames $Repository)) {
        if ($featureName -isnot [string] -or [string]::IsNullOrWhiteSpace($featureName)) { continue }
        $feat = Get-FeatureJsonFromRef $Repository "feature/$featureName" $featureName
        if ($null -eq $feat) { continue }
        $baseName = Get-FeatureBase -Feature $feat
        if ($candidateSet.Contains($baseName)) { [void]$recorded.Add($baseName) }
    }

    $treeRefs = [System.Collections.Generic.List[string]]::new()
    foreach ($candidate in $candidateSet) { $treeRefs.Add($candidate) }
    if ($hasMain) { $treeRefs.Add('main') }

    foreach ($ref in $treeRefs) {
        $paths = @(Invoke-GitRepo $Repository 'ls-tree' '-r' '--name-only' $ref '--' 'docs/features' 'docs/briefs')
        foreach ($path in $paths) {
            if ($path -isnot [string] -or [string]::IsNullOrWhiteSpace($path)) { continue }
            if ($path -cmatch '^docs/features/([^/]+)/feature\.json$') {
                $feat = Get-FeatureJsonFromRef $Repository $ref $Matches[1]
                if ($null -eq $feat) { continue }
                $baseName = Get-FeatureBase -Feature $feat
                if ($candidateSet.Contains($baseName)) { [void]$recorded.Add($baseName) }
            } elseif ($path -cmatch '^docs/briefs/[^/]+\.md$') {
                $briefLines = @(Get-GitObjectLines -Repository $Repository -Object "${ref}:${path}")
                foreach ($briefLine in $briefLines) {
                    if ($briefLine -isnot [string]) { continue }
                    $line = $briefLine.TrimEnd("`r")
                    if ($line -cmatch '^Base: ([^ ]+)$') {
                        $baseName = $Matches[1]
                        if ($candidateSet.Contains($baseName)) { [void]$recorded.Add($baseName) }
                    }
                }
            }
        }
    }

    $arr = [string[]] @($recorded)
    [Array]::Sort($arr, [StringComparer]::Ordinal)
    Write-Output $arr -NoEnumerate
    } finally {
        Exit-GitCatFileScope
    }
}

# A commit tree names <b> when a brief line is exactly "Base: <b>" or a feature.json base is <b>.
$script:TestCommitTreeNamesBase = {
    param([string]$CommitRepository, [string]$Sha, [string]$BaseName)
    $paths = @(Invoke-GitRepo $CommitRepository 'ls-tree' '-r' '--name-only' $Sha '--' 'docs/briefs' 'docs/features')
    foreach ($path in $paths) {
        if ($path -isnot [string] -or [string]::IsNullOrWhiteSpace($path)) { continue }
        if ($path -cmatch '^docs/features/([^/]+)/feature\.json$') {
            $featureName = $Matches[1]
            $feat = Get-FeatureJsonFromRef $CommitRepository $Sha $featureName
            if ($null -eq $feat) { continue }
            if ((Get-FeatureBase -Feature $feat) -ceq $BaseName) { return $true }
        } elseif ($path -cmatch '^docs/briefs/[^/]+\.md$') {
            $briefLines = @(Get-GitObjectLines -Repository $CommitRepository -Object "${Sha}:${path}")
            foreach ($briefLine in $briefLines) {
                if ($briefLine -isnot [string]) { continue }
                $briefText = $briefLine.TrimEnd("`r")
                if ($briefText -cmatch '^Base: ([^ ]+)$' -and $Matches[1] -ceq $BaseName) { return $true }
            }
        }
    }
    return $false
}

function Get-UndeliveredBaseCommits {
    param(
        [string]$Repository,
        [string]$Base,
        [string]$Target = 'main'
    )
    & git -C $Repository show-ref --verify --quiet "refs/heads/$Base" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { return $null }
    & git -C $Repository rev-parse --verify --quiet "$Target^{commit}" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { return $null }

    # 1. Oldest first-parent commit whose tree holds a record naming this base.
    $start = $null
    $logLines = @(Invoke-GitRepo $Repository 'log' '--first-parent' '--reverse' '--format=%H' $Base '--' 'docs/briefs' 'docs/features')
    Enter-GitCatFileScope
    try {
        foreach ($line in $logLines) {
            if ($line -isnot [string]) { continue }
            $sha = $line.Trim()
            if ($sha -notmatch '^[0-9a-f]{40}$') { continue }
            if (& $script:TestCommitTreeNamesBase $Repository $sha $Base) {
                $start = $sha
                break
            }
        }
    } finally {
        Exit-GitCatFileScope
    }
    if ([string]::IsNullOrEmpty($start)) { return $null }

    # 2. K is the newest first-parent commit of <b> that <target> already has.
    #    n = 0 means the whole chain is in <target>, so K is the tip.
    $countLines = @(Invoke-GitRepo $Repository 'rev-list' '--count' '--first-parent' $Base "^$Target")
    $n = -1
    foreach ($line in $countLines) {
        if ($line -is [string] -and $line.Trim() -match '^\d+$') {
            $n = [int]$line.Trim()
            break
        }
    }
    if ($n -lt 0) { throw "git rev-list --count --first-parent $Base ^$Target" }
    $kLines = @(Invoke-GitRepo $Repository 'rev-list' '--first-parent' "--skip=$n" '-n' '1' $Base)
    $k = $null
    foreach ($line in $kLines) {
        if ($line -is [string] -and $line.Trim() -match '^[0-9a-f]{40}$') {
            $k = $line.Trim()
            break
        }
    }
    if ([string]::IsNullOrEmpty($k)) { return $null }

    # 3. Only pre-base history is in <target>.
    if (-not (Test-CommitIsAncestor -Repository $Repository -Ancestor $start -Descendant $k)) {
        return $null
    }

    # 4. Newest Xagent-Delivery whose base token is exactly this base. An unresolvable sha is not covered.
    #    The delivery merge commit itself covers too, when the delivered sha resolves and is in its
    #    history: after a delivery, merging the target back into <b> may fast-forward <b> onto
    #    that merge, which puts it on <b>'s first-parent chain.
    $covered = $null
    $deliveryCommit = $null
    $wantBase = "base=$Base"
    $trailerLines = @(Invoke-GitRepo $Repository 'log' '--first-parent' '--format=%H %(trailers:key=Xagent-Delivery,valueonly,separator=%x20)' $Target)
    foreach ($raw in $trailerLines) {
        if ($raw -isnot [string]) { continue }
        $toks = @($raw.Trim() -split '\s+' | Where-Object { -not [string]::IsNullOrEmpty($_) })
        if ($toks.Count -lt 2 -or $toks[0] -notmatch '^[0-9a-f]{40}$') { continue }
        $baseHit = $false
        $shaTok = $null
        foreach ($tok in @($toks | Select-Object -Skip 1)) {
            if ($tok -ceq $wantBase) { $baseHit = $true }
            elseif ($null -eq $shaTok -and $tok -cmatch '^sha=([0-9a-fA-F]{40})$') { $shaTok = $Matches[1] }
        }
        if (-not $baseHit) { continue }
        if ($shaTok) { $covered = $shaTok; $deliveryCommit = $toks[0] }
        break
    }
    if ($covered -and (Test-CommitIsAncestor -Repository $Repository -Ancestor $k -Descendant $covered)) {
        return $null
    }
    if ($deliveryCommit -and
        (Test-CommitIsAncestor -Repository $Repository -Ancestor $covered -Descendant $deliveryCommit) -and
        (Test-CommitIsAncestor -Repository $Repository -Ancestor $k -Descendant $deliveryCommit)) {
        return $null
    }
    return [pscustomobject]@{
        base = $Base
        sha  = $k
    }
}

function Test-BriefHasBaseClaimLine {
    param([object[]]$Lines)
    foreach ($raw in $Lines) {
        if ($raw -isnot [string]) { continue }
        $line = $raw.TrimEnd("`r")
        if ($line -cmatch '^Base:') { return $true }
    }
    return $false
}

function Get-SourcePathsFromBriefLines {
    param([object[]]$Lines)
    $targets = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($raw in $Lines) {
        if ($raw -isnot [string]) { continue }
        $line = $raw.TrimEnd("`r")
        if ($line -cmatch '^Source: (.+)$') {
            $val = $Matches[1].Trim()
            if (-not [string]::IsNullOrWhiteSpace($val)) { [void]$targets.Add($val) }
        }
    }
    return $targets
}

function Get-ClaimedDesignDocPaths {
    param([string]$Repository, [string]$Base)
    $claimed = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($featureName in @(Get-FeatureJsonNames $Repository $Base)) {
        $feat = Get-FeatureJsonFromRef $Repository $Base $featureName
        if ($null -eq $feat) { continue }
        $prop = $feat.PSObject.Properties['designDoc']
        if ($null -eq $prop -or $prop.Value -isnot [string]) { continue }
        $doc = $prop.Value.Trim()
        if (-not [string]::IsNullOrWhiteSpace($doc)) { [void]$claimed.Add($doc) }
    }
    foreach ($featureName in @(Get-FeatureBranchNames $Repository)) {
        $feat = Get-FeatureJsonFromRef $Repository "feature/$featureName" $featureName
        if ($null -eq $feat) { continue }
        $prop = $feat.PSObject.Properties['designDoc']
        if ($null -eq $prop -or $prop.Value -isnot [string]) { continue }
        $doc = $prop.Value.Trim()
        if (-not [string]::IsNullOrWhiteSpace($doc)) { [void]$claimed.Add($doc) }
    }
    return [string[]]@($claimed)
}

function Get-DocClaims {
    param(
        [string]$Repository,
        [string]$Base
    )

    Enter-GitCatFileScope
    try {
    $allPaths = @(Invoke-GitRepo $Repository 'ls-tree' '-r' '--name-only' $Base '--' 'docs/designs' 'docs/briefs')
    $candidates = [System.Collections.Generic.List[string]]::new()
    foreach ($path in $allPaths) {
        if ($path -isnot [string] -or [string]::IsNullOrWhiteSpace($path)) { continue }
        if ($path -cmatch '^docs/(designs|briefs)/[^/]+\.md$') { [void]$candidates.Add($path) }
    }

    $hasMain = Test-HeadRefExists $Repository 'main'
    $pool = [System.Collections.Generic.List[string]]::new()
    foreach ($path in $candidates) {
        if ($hasMain -and (Test-GitRefPathExists $Repository 'main' $path)) { continue }
        [void]$pool.Add($path)
    }

    $designDocs = @(Get-ClaimedDesignDocPaths -Repository $Repository -Base $Base)
    $sourceClaimed = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($briefPath in $allPaths) {
        if ($briefPath -isnot [string] -or [string]::IsNullOrWhiteSpace($briefPath)) { continue }
        if ($briefPath -cnotmatch '^docs/briefs/[^/]+\.md$') { continue }
        $lines = @(Get-GitObjectLines -Repository $Repository -Object "${Base}:${briefPath}")
        foreach ($t in @(Get-SourcePathsFromBriefLines -Lines $lines)) { [void]$sourceClaimed.Add($t) }
    }

    $unadopted = [System.Collections.Generic.List[string]]::new()
    foreach ($path in $pool) {
        $claimed = $false
        if ($path -cmatch '^docs/briefs/') {
            $lines = @(Get-GitObjectLines -Repository $Repository -Object "${Base}:${path}")
            if (Test-BriefHasBaseClaimLine -Lines $lines) { $claimed = $true }
        }
        if ($designDocs -contains $path) { $claimed = $true }
        if ($sourceClaimed.Contains($path)) { $claimed = $true }
        if (-not $claimed) { [void]$unadopted.Add($path) }
    }

    $arr = [string[]]@($unadopted)
    [Array]::Sort($arr, [StringComparer]::Ordinal)
    Write-Output $arr -NoEnumerate
    } finally {
        Exit-GitCatFileScope
    }
}

# refs/heads only: a tag of the same name is not the branch.
function Test-HeadRefExists {
    param([string]$Repository, [string]$BranchName)
    & git -C $Repository show-ref --verify --quiet "refs/heads/$BranchName" 2>&1 | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Get-HeadNameSet {
    param([string]$Repository)
    $set = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $lines = @(Invoke-GitRepo $Repository 'for-each-ref' '--format=%(refname:short)' 'refs/heads/')
    foreach ($line in $lines) {
        if ($line -is [string] -and -not [string]::IsNullOrWhiteSpace($line)) { [void]$set.Add($line) }
    }
    return $set
}

function Get-ReachableCommitSet {
    param([string]$Repository, [string]$Rev)
    $set = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    & git -C $Repository rev-parse --verify --quiet "$Rev^{commit}" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { return $set }
    $lines = @(Invoke-GitRepo $Repository 'rev-list' $Rev)
    foreach ($line in $lines) {
        if ($line -is [string] -and $line -match '^[0-9a-fA-F]{40}$') { [void]$set.Add($line) }
    }
    return $set
}

function Test-ListedHead {
    param(
        [string]$Repository,
        [string]$Name,
        $HeadNames
    )
    if ($null -ne $HeadNames) { return $HeadNames.Contains([string]$Name) }
    return (Test-HeadRefExists $Repository $Name)
}

function Test-ListedAncestor {
    param(
        [string]$Repository,
        [string]$Ancestor,
        [string]$Descendant,
        $MainCommits
    )
    if ($Descendant -ceq 'main' -and $null -ne $MainCommits) {
        return $MainCommits.Contains([string]$Ancestor)
    }
    return (Test-CommitIsAncestor -Repository $Repository -Ancestor $Ancestor -Descendant $Descendant)
}

function Test-GitRefPathExists {
    param([string]$Repository, [string]$Ref, [string]$Path)
    & git -C $Repository cat-file -e "${Ref}:${Path}" 2>&1 | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Get-BriefBaseVoteFromLines {
    param([object[]]$Lines)
    foreach ($raw in $Lines) {
        if ($raw -isnot [string]) { continue }
        $line = $raw.TrimEnd("`r")
        if ($line -cmatch '^Base: (.+)$') { return $Matches[1] }
    }
    return $null
}

function Assert-BriefBaseVoteValue {
    param([string]$Repository, [string]$BriefName, [string]$Value)
    if ($Value -ceq 'main') { return }
    if ($Value -isnot [string] -or -not [regex]::IsMatch($Value, $script:FeatureBasePattern)) {
        throw "brief $BriefName names an unusable base: $Value"
    }
    if (-not (Test-HeadRefExists $Repository $Value)) {
        throw "brief $BriefName names an unusable base: $Value"
    }
}

function Assert-UsableBaseBranch {
    param([string]$Repository, [string]$BranchName)
    if ($BranchName -ceq 'main') { return }
    if ($BranchName -isnot [string] -or -not [regex]::IsMatch($BranchName, $script:FeatureBasePattern)) {
        throw "not a usable base branch: $BranchName"
    }
    if (-not (Test-HeadRefExists $Repository $BranchName)) {
        throw "not a usable base branch: $BranchName"
    }
}

function Get-ResolveBaseBranchBriefVotes {
    param([string]$Repository, [string]$Name)
    $briefPath = "docs/briefs/$Name.md"
    $votes = [System.Collections.Generic.List[object]]::new()

    $brainstormPath = Join-Path $Repository ".xagent/brainstorm/$Name/concepts_brief.md"
    if (Test-Path -LiteralPath $brainstormPath) {
        $vote = Get-BriefBaseVoteFromLines -Lines @(Get-Content -LiteralPath $brainstormPath)
        if ($null -ne $vote) {
            [void]$votes.Add([pscustomobject]@{ value = $vote; place = '.xagent' })
        }
    }

    $checkout = @(Invoke-GitRepo $Repository 'rev-parse' '--abbrev-ref' 'HEAD')[0]
    if ($checkout -is [string] -and $checkout -ne 'HEAD') {
        if (Test-GitRefPathExists $Repository $checkout $briefPath) {
            $lines = @(Get-GitObjectLines -Repository $Repository -Object "${checkout}:$briefPath")
            $vote = Get-BriefBaseVoteFromLines -Lines $lines
            if ($null -ne $vote) {
                [void]$votes.Add([pscustomobject]@{ value = $vote; place = $checkout })
            }
        }
    }

    if (Test-HeadRefExists $Repository 'main') {
        if (Test-GitRefPathExists $Repository 'main' $briefPath) {
            $lines = @(Get-GitObjectLines -Repository $Repository -Object "main:$briefPath")
            $vote = Get-BriefBaseVoteFromLines -Lines $lines
            if ($null -ne $vote) {
                [void]$votes.Add([pscustomobject]@{ value = $vote; place = 'main' })
            }
        }
    }

    $recordedBases = Get-RecordedBaseBranches -Repository $Repository
    foreach ($baseBranch in @($recordedBases)) {
        if ($baseBranch -isnot [string] -or [string]::IsNullOrWhiteSpace($baseBranch)) { continue }
        if (Test-GitRefPathExists $Repository $baseBranch $briefPath) {
            $lines = @(Get-GitObjectLines -Repository $Repository -Object "${baseBranch}:$briefPath")
            $vote = Get-BriefBaseVoteFromLines -Lines $lines
            if ($null -ne $vote) {
                [void]$votes.Add([pscustomobject]@{ value = $vote; place = $baseBranch })
            }
        }
    }

    return $votes.ToArray()
}

function Get-ResolveBaseBranchSituation {
    param([string]$Repository)
    $checkout = @(Invoke-GitRepo $Repository 'rev-parse' '--abbrev-ref' 'HEAD')[0]
    if ($checkout -eq 'HEAD') { return $null }
    if ($checkout -cmatch '^feature/(.+)$') {
        $featureName = $Matches[1]
        $feat = Get-FeatureJsonFromRef $Repository "feature/$featureName" $featureName
        if ($null -ne $feat) {
            return [pscustomobject]@{
                base     = (Get-FeatureBase -Feature $feat)
                baseFrom = 'feature'
            }
        }
    }
    if ($checkout -cne 'main' -and -not $checkout.StartsWith('feature/', [StringComparison]::Ordinal) -and -not $checkout.StartsWith('fix/', [StringComparison]::Ordinal)) {
        Assert-UsableBaseBranch -Repository $Repository -BranchName $checkout
        return [pscustomobject]@{
            base     = $checkout
            baseFrom = 'checkout'
        }
    }
    return $null
}

function Resolve-BaseBranch {
    param(
        [Parameter(Mandatory)]
        [string]$Repository,
        [Parameter(Mandatory)]
        [string]$Name,
        [string]$Base
    )

    if ($PSBoundParameters.ContainsKey('Base')) {
        Assert-UsableBaseBranch -Repository $Repository -BranchName $Base
        return [pscustomobject]@{
            base     = $Base
            baseFrom = 'flag'
        }
    }

    $voteList = @(Get-ResolveBaseBranchBriefVotes -Repository $Repository -Name $Name)
    $briefVote = $null
    if (@($voteList).Count -gt 0) {
        $firstVote = $voteList[0]
        Assert-BriefBaseVoteValue -Repository $Repository -BriefName $Name -Value $firstVote.value
        $briefVote = $firstVote.value
        for ($i = 1; $i -lt $voteList.Count; $i++) {
            $entry = $voteList[$i]
            Assert-BriefBaseVoteValue -Repository $Repository -BriefName $Name -Value $entry.value
            if ($entry.value -cne $briefVote) {
                throw "brief $Name says $briefVote on $($firstVote.place) and $($entry.value) on $($entry.place)"
            }
        }
    }

    $situation = Get-ResolveBaseBranchSituation -Repository $Repository

    if ($null -ne $briefVote -and $null -ne $situation) {
        if ($briefVote -cne $situation.base) {
            throw "brief says $briefVote, checkout says $($situation.base); pass -Base"
        }
        return [pscustomobject]@{
            base     = $briefVote
            baseFrom = 'brief'
        }
    }
    if ($null -ne $briefVote) {
        return [pscustomobject]@{
            base     = $briefVote
            baseFrom = 'brief'
        }
    }
    if ($null -ne $situation) {
        return [pscustomobject]@{
            base     = $situation.base
            baseFrom = $situation.baseFrom
        }
    }
    return [pscustomobject]@{
        base     = 'main'
        baseFrom = 'default'
    }
}

function Resolve-MergeTarget {
    param(
        [Parameter(Mandatory)]
        [string]$Repository,
        [string]$Name
    )

    if ($PSBoundParameters.ContainsKey('Name') -and -not [string]::IsNullOrWhiteSpace($Name)) {
        $feat = Get-FeatureJsonFromRef $Repository "feature/$Name" $Name
        if ($null -eq $feat) { throw "no feature record for $Name" }
        return (Get-FeatureBase -Feature $feat)
    }

    $checkout = @(Invoke-GitRepo $Repository 'rev-parse' '--abbrev-ref' 'HEAD')[0]
    if ($checkout -eq 'HEAD') { throw 'not on main or a base branch: HEAD' }
    if ($checkout -ceq 'main') { return 'main' }
    $recorded = Get-RecordedBaseBranches -Repository $Repository
    if (@($recorded) -ccontains $checkout) { return $checkout }
    throw "not on main or a base branch: $checkout"
}

function Test-FeatureSignedOff {
    param([object]$Feature)
    if ($null -eq $Feature) { return $false }
    $gatesProp = $Feature.PSObject.Properties['gates']
    if ($null -eq $gatesProp -or $null -eq $gatesProp.Value) { return $false }
    return $null -ne $gatesProp.Value.PSObject.Properties['signed-off']
}

function Get-SignedOffSha {
    param([object]$Feature)
    if (-not (Test-FeatureSignedOff $Feature)) { return $null }
    $gate = $Feature.gates.PSObject.Properties['signed-off'].Value
    if ($null -eq $gate) { return $null }
    $shaProp = $gate.PSObject.Properties['sha']
    if ($null -eq $shaProp -or $null -eq $shaProp.Value) { return $null }
    $sha = $shaProp.Value
    if ($sha -isnot [string]) { return $null }
    $sha = $sha.Trim()
    if ([string]::IsNullOrWhiteSpace($sha)) { return $null }
    return $sha
}

function Get-FeatureJsonNames {
    param([string]$Repository, [string]$Ref)
    $names = [System.Collections.Generic.List[string]]::new()
    $paths = @(Invoke-GitRepo $Repository 'ls-tree' '-r' '--name-only' $Ref '--' 'docs/features')
    foreach ($path in $paths) {
        if ($path -isnot [string] -or [string]::IsNullOrWhiteSpace($path)) { continue }
        if ($path -cmatch '^docs/features/([^/]+)/feature\.json$') {
            [void]$names.Add($Matches[1])
        }
    }
    return $names.ToArray()
}

function New-FeatureListRow {
    param(
        [string]$Repository,
        [string]$Name,
        [object]$Feature,
        [string]$Stage,
        $HeadNames = $null,
        $MainCommits = $null
    )
    $base = Get-FeatureBase -Feature $Feature
    $shippedToMain = $false
    $sha = Get-SignedOffSha $Feature
    if ($null -ne $sha) {
        $shippedToMain = Test-ListedAncestor -Repository $Repository -Ancestor $sha -Descendant 'main' -MainCommits $MainCommits
    }
    return [pscustomobject]@{
        name          = $Name
        stage         = $Stage
        base          = $base
        shippedToMain = [bool]$shippedToMain
        baseExists    = [bool](Test-ListedHead $Repository $base $HeadNames)
    }
}

function Get-EffectiveStage {
    param(
        [string]$Repository,
        [string]$BranchName,
        [object]$Feature,
        $HeadNames = $null,
        $MainCommits = $null
    )
    if (-not $Feature) { return $null }
    $stored = [string]$Feature.stage
    if ($stored -eq 'abandoned') { return 'abandoned' }
    $base = Get-FeatureBase -Feature $Feature
    # A feature based on main cannot be done until refs/heads/main exists.
    if ($base -ceq 'main' -and -not (Test-ListedHead $Repository 'main' $HeadNames)) { return $stored }
    $signed = Test-FeatureSignedOff $Feature
    if (-not (Test-ListedHead $Repository "feature/$BranchName" $HeadNames)) {
        if ($signed) { return 'done' }
        return $null
    }
    if (-not (Test-ListedHead $Repository $base $HeadNames)) {
        if ($signed) {
            $sha = Get-SignedOffSha $Feature
            if ($null -ne $sha -and (Test-ListedAncestor -Repository $Repository -Ancestor $sha -Descendant 'main' -MainCommits $MainCommits)) {
                return 'done'
            }
            return 'base-missing'
        }
        return $stored
    }
    if ($signed -and (Test-CommitIsAncestor -Repository $Repository -Ancestor "feature/$BranchName" -Descendant $base)) {
        return 'done'
    }
    return $stored
}

function Get-FeatureList {
    param(
        [string]$Repository,
        [string[]]$RecordedBases
    )
    Enter-GitCatFileScope
    try {
    $result = [System.Collections.Generic.List[object]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $headNames = Get-HeadNameSet $Repository
    $mainCommits = Get-ReachableCommitSet $Repository 'main'

    foreach ($n in @(Get-FeatureBranchNames $Repository)) {
        if ($n -isnot [string] -or [string]::IsNullOrWhiteSpace($n)) { continue }
        $feat = Get-FeatureJsonFromRef $Repository "feature/$n" $n
        if (-not $feat) { continue }
        $eff = Get-EffectiveStage $Repository $n $feat $headNames $mainCommits
        if ($null -eq $eff) { continue }
        [void]$result.Add((New-FeatureListRow $Repository $n $feat $eff $headNames $mainCommits))
        [void]$seen.Add($n)
    }

    # -NoEnumerate returns the name array as one object; assign before unwrapping.
    if ($PSBoundParameters.ContainsKey('RecordedBases')) {
        $recordedBases = $RecordedBases
    } else {
        $recordedBases = Get-RecordedBaseBranches -Repository $Repository
    }
    foreach ($baseName in @($recordedBases)) {
        if ($baseName -isnot [string] -or [string]::IsNullOrWhiteSpace($baseName)) { continue }
        $fromBase = [System.Collections.Generic.List[object]]::new()
        foreach ($n in @(Get-FeatureJsonNames $Repository $baseName)) {
            if ($n -isnot [string] -or -not (Test-FeatureName $n)) { continue }
            if ($seen.Contains($n)) { continue }
            $feat = Get-FeatureJsonFromRef $Repository $baseName $n
            if (-not $feat) { continue }
            $recordBase = Get-FeatureBase -Feature $feat
            if ($recordBase -cne $baseName) { continue }
            if ([string]$feat.stage -ceq 'abandoned') { continue }
            if (-not (Test-FeatureSignedOff $feat)) { continue }
            $eff = Get-EffectiveStage $Repository $n $feat $headNames $mainCommits
            if ($null -eq $eff) { continue }
            [void]$fromBase.Add((New-FeatureListRow $Repository $n $feat $eff $headNames $mainCommits))
            [void]$seen.Add($n)
        }
        foreach ($row in @($fromBase | Sort-Object { $_.name })) {
            if ($null -eq $row) { continue }
            [void]$result.Add($row)
        }
    }

    if (Test-ListedHead $Repository 'main' $headNames) {
        $fromMain = [System.Collections.Generic.List[object]]::new()
        foreach ($n in @(Get-FeatureJsonNames $Repository 'main')) {
            if ($n -isnot [string] -or -not (Test-FeatureName $n)) { continue }
            if ($seen.Contains($n)) { continue }
            $feat = Get-FeatureJsonFromRef $Repository 'main' $n
            if (-not $feat) { continue }
            $null = Get-FeatureBase -Feature $feat
            if (-not $feat.PSObject.Properties['gates']) { continue }
            if ([string]$feat.stage -eq 'abandoned') { continue }
            if (-not $feat.gates.PSObject.Properties['signed-off']) { continue }
            $eff = Get-EffectiveStage $Repository $n $feat $headNames $mainCommits
            if ($null -eq $eff) { continue }
            [void]$fromMain.Add((New-FeatureListRow $Repository $n $feat $eff $headNames $mainCommits))
            [void]$seen.Add($n)
        }
        foreach ($row in @($fromMain | Sort-Object { $_.name })) {
            if ($null -eq $row) { continue }
            [void]$result.Add($row)
        }
    }

    return $result.ToArray()
    } finally {
        Exit-GitCatFileScope
    }
}

function Get-InProgressFeatures([string]$Repository) {
    return @(Get-FeatureList $Repository | Where-Object {
            $_.stage -ne 'done' -and $_.stage -ne 'abandoned' -and $_.stage -ne 'base-missing'
        })
}

function Test-FeatureName([string]$n) {
    return ($n -cmatch '^[a-z0-9][a-z0-9-]{0,30}$')
}

#endregion

#region paths and messages

function Normalize-ScopePath([string]$Path) {
    $p = ([string]$Path) -replace '\\', '/'
    $p = $p.ToLowerInvariant()
    if ($p.StartsWith('./', [StringComparison]::Ordinal)) { $p = $p.Substring(2) }
    return $p
}

function Convert-ScopeGlobToRegex([string]$Glob) {
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.Append('^')
    $i = 0
    while ($i -lt $Glob.Length) {
        $c = $Glob[$i]
        if ($c -eq '*' -and ($i + 1) -lt $Glob.Length -and $Glob[$i + 1] -eq '*') {
            if (($i + 2) -lt $Glob.Length -and $Glob[$i + 2] -eq '/') {
                [void]$sb.Append('(?:[^/]+/)*')
                $i += 3
            } else {
                [void]$sb.Append('(?s:.*)')
                $i += 2
            }
        } elseif ($c -eq '*') {
            [void]$sb.Append('[^/]*')
            $i++
        } elseif ($c -eq '?') {
            [void]$sb.Append('[^/]')
            $i++
        } else {
            if ($c -match '[\.\+\^\$\{\}\(\)\|\[\]\\]') { [void]$sb.Append('\') }
            [void]$sb.Append($c)
            $i++
        }
    }
    [void]$sb.Append('$')
    return $sb.ToString()
}

function Test-PathInScope {
    param([string]$Path, [string[]]$ScopeFiles)
    $normPath = Normalize-ScopePath $Path
    foreach ($entry in @($ScopeFiles)) {
        $normEntry = Normalize-ScopePath $entry
        if ($normEntry.EndsWith('/')) {
            if ($normPath.StartsWith($normEntry, [StringComparison]::Ordinal)) { return $true }
            continue
        }
        if ($normEntry -notmatch '[\*\?]') {
            if ($normPath -ceq $normEntry) { return $true }
            continue
        }
        $rx = Convert-ScopeGlobToRegex $normEntry
        if ([regex]::IsMatch($normPath, $rx)) { return $true }
    }
    return $false
}

function Test-CachePath([string]$Path) {
    $norm = ([string]$Path) -replace '\\', '/'
    $segments = $norm -split '/'
    $cacheSegs = @('__pycache__', '.pytest_cache', '.mypy_cache', '.ruff_cache')
    foreach ($seg in $segments) {
        if ($cacheSegs -ccontains $seg) { return $true }
    }
    $leaf = $segments[$segments.Count - 1]
    if ($leaf.EndsWith('.pyc', [StringComparison]::Ordinal)) { return $true }
    return $false
}

function Test-MergeBlockingPorcelainLine([string]$Line) {
    $line = ([string]$Line).TrimEnd("`r")
    if (-not $line) { return $false }
    if ($line.StartsWith('?? ')) {
        $path = $line.Substring(3).Trim()
        if ($path.StartsWith('"') -and $path.EndsWith('"')) {
            $path = $path.Substring(1, $path.Length - 2)
        }
        $path = $path -replace '\\', '/'
        if (Test-CachePath $path) { return $false }
    }
    return $true
}

function Limit-CommitMessage([string]$msg) {
    if ($msg.Length -le 72) { return $msg }
    $head72 = $msg.Substring(0, 72)
    $lastSpace = -1
    for ($i = 40; $i -lt 72; $i++) {
        if ($head72[$i] -eq ' ') { $lastSpace = $i }
    }
    if ($lastSpace -ge 40) {
        $result = $head72.Substring(0, $lastSpace)
    } else {
        $result = $msg.Substring(0, 71)
    }
    $result = $result -replace '[ ,;:\-\u2013]+$', ''
    return $result + [char]0x2026
}

#endregion

#region sandbox plumbing

function New-TaskTestWrapper {
    param([string]$TestCommand)
    $wrapper = @"
[Console]::OutputEncoding = [Text.UTF8Encoding]::new(`$false)
`$ErrorActionPreference = 'Stop'
`$global:LASTEXITCODE = 0
try { & { $TestCommand } 2>&1 | ForEach-Object { "`$_" } } catch { "`$_"; exit 1 }
exit `$LASTEXITCODE
"@
    $bytes = [Text.Encoding]::Unicode.GetBytes($wrapper)
    return [Convert]::ToBase64String($bytes)
}

function Get-VerifySandboxProcessStartInfo {
    param(
        [string]$DelegateScript,
        [string]$Repository,
        [string]$WorktreePath,
        [string]$FeatureName,
        [string]$TestCommand,
        [int]$TimeoutSec
    )
    $encoded = New-TaskTestWrapper -TestCommand $TestCommand
    $commandArg = '[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false); pwsh -NoProfile -NonInteractive -EncodedCommand ' + $encoded + '; exit $LASTEXITCODE'
    $pwshPath = (Get-Command pwsh).Source
    $repoFull = [IO.Path]::GetFullPath($Repository)
    $wtFull = [IO.Path]::GetFullPath($WorktreePath)
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $pwshPath
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
    $psi.StandardErrorEncoding = [Text.UTF8Encoding]::new($false)
    $sandboxArgs = @(
            '-NoProfile', '-File', $DelegateScript, '-SandboxRun', '-Repo', $repoFull,
            '-Worktree', $wtFull
        )
    if (-not [string]::IsNullOrEmpty($FeatureName)) {
        $sandboxArgs += @('-Feature', $FeatureName)
    }
    $sandboxArgs += @('-Command', $commandArg, '-TimeoutSec', "$TimeoutSec")
    foreach ($a in $sandboxArgs) {
        $psi.ArgumentList.Add($a) | Out-Null
    }
    return $psi
}

function Get-DelegateSandboxJsonFromStdout {
    param([string]$Stdout)
    if ([string]::IsNullOrEmpty($Stdout)) { return $null }
    $last = $null
    foreach ($ln in ($Stdout -split "`n")) {
        $t = $ln.TrimEnd("`r")
        if (-not [string]::IsNullOrWhiteSpace($t)) { $last = $t }
    }
    if ($null -eq $last) { return $null }
    try {
        $obj = $last | ConvertFrom-Json
    } catch {
        return $null
    }
    if ($null -eq $obj -or $obj -isnot [pscustomobject]) { return $null }
    if ($null -eq $obj.PSObject.Properties['ok']) { return $null }
    return $obj
}

function ConvertFrom-DelegateSandboxResult {
    param(
        [pscustomobject]$Obj,
        [string]$TestCommand,
        [int]$TimeoutSec
    )
    $base = @{
        command = $TestCommand
        where   = 'sandbox'
    }
    $okProp = $Obj.PSObject.Properties['ok']
    $okVal = $okProp.Value
    if ($okVal -eq $false) {
        $err = ''
        if ($null -ne $Obj.PSObject.Properties['error']) {
            $err = [string]$Obj.error
        }
        $status = 'sandbox-error'
        if ($err.StartsWith('sandbox: no free slot')) {
            $status = 'slot-busy'
        }
        return ($base + @{
            passed   = $false
            exitCode = -1
            tail     = ''
            setup    = @{ status = $status; message = $err; proposal = $null }
        })
    }
    $stProp = $Obj.PSObject.Properties['status']
    if ($null -eq $stProp) {
        return ($base + @{
            passed   = $false
            exitCode = -1
            tail     = ''
            setup    = @{ status = 'sandbox-error'; message = 'delegate.ps1 returned status '; proposal = $null }
        })
    }
    $status = [string]$stProp.Value
    switch ($status) {
        'environment-missing' {
            $msg = ''
            if ($null -ne $Obj.PSObject.Properties['message']) { $msg = [string]$Obj.message }
            $proposal = $null
            if ($null -ne $Obj.PSObject.Properties['proposal']) { $proposal = $Obj.proposal }
            return ($base + @{
                passed   = $false
                exitCode = -1
                tail     = ''
                setup    = @{ status = 'environment-missing'; message = $msg; proposal = $proposal }
            })
        }
        'ran' {
            $code = 0
            if ($null -ne $Obj.PSObject.Properties['exitCode']) {
                $code = [int]$Obj.exitCode
            }
            $tailArr = @()
            if ($null -ne $Obj.PSObject.Properties['tail'] -and $null -ne $Obj.tail) {
                $tailArr = @($Obj.tail | ForEach-Object { [string]$_ })
            }
            return ($base + @{
                passed   = ($code -eq 0)
                exitCode = $code
                tail     = ($tailArr -join "`n")
                setup    = $null
            })
        }
        'timeout' {
            $tailArr = @()
            if ($null -ne $Obj.PSObject.Properties['tail'] -and $null -ne $Obj.tail) {
                $tailArr = @($Obj.tail | ForEach-Object { [string]$_ })
            }
            $tailArr += "timed out after $TimeoutSec s"
            return ($base + @{
                passed   = $false
                exitCode = -1
                tail     = ($tailArr -join "`n")
                setup    = $null
            })
        }
        default {
            return ($base + @{
                passed   = $false
                exitCode = -1
                tail     = ''
                setup    = @{ status = 'sandbox-error'; message = "delegate.ps1 returned status $status"; proposal = $null }
            })
        }
    }
}

#endregion

#region locks

$script:WorkLockStack = [System.Collections.Generic.List[string]]::new()

function Test-WorkLockIsLive {
    param([string]$LockPath)
    try {
        $raw = [IO.File]::ReadAllText($LockPath)
        $obj = $raw | ConvertFrom-Json
        if ($null -eq $obj.pid -or $null -eq $obj.startTime) { return $false }
        $theirIso = ([datetime]$obj.startTime).ToUniversalTime().ToString('o')
        try {
            $proc = Get-Process -Id ([int]$obj.pid) -ErrorAction Stop
            $procIso = $proc.StartTime.ToUniversalTime().ToString('o')
            return ($procIso -eq $theirIso)
        } catch {
            return $false
        }
    } catch {
        return $false
    }
}

function Enter-WorkLock {
    param(
        [string]$Path,
        [string]$Busy
    )
    $full = [IO.Path]::GetFullPath($Path)
    $parent = [IO.Path]::GetDirectoryName($full)
    if (-not [string]::IsNullOrEmpty($parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    $myStart = (Get-Process -Id $PID).StartTime.ToUniversalTime()
    $body = (@{ pid = $PID; startTime = $myStart.ToString('o') } | ConvertTo-Json -Compress)
    $utf8 = [Text.UTF8Encoding]::new($false)

    $stream = $null
    try {
        try {
            $stream = [IO.File]::Open($full, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
        } catch [IO.IOException] {
            if (Test-WorkLockIsLive $full) {
                throw $Busy
            }
            Remove-Item -LiteralPath $full -Force -ErrorAction SilentlyContinue
            try {
                $stream = [IO.File]::Open($full, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
            } catch [IO.IOException] {
                throw $Busy
            }
        }
        try {
            $writer = [IO.StreamWriter]::new($stream, $utf8)
            try {
                $writer.Write($body)
            } finally {
                $writer.Dispose()
                $stream = $null
            }
        } finally {
            if ($null -ne $stream) { $stream.Dispose() }
        }
        [void]$script:WorkLockStack.Add($full)
    } catch {
        if ($null -ne $stream) { $stream.Dispose() }
        throw
    }
}

function Exit-WorkLock {
    param([string]$Path)
    $full = [IO.Path]::GetFullPath($Path)
    $idx = -1
    for ($i = 0; $i -lt $script:WorkLockStack.Count; $i++) {
        if ($script:WorkLockStack[$i] -ieq $full) {
            $idx = $i
            break
        }
    }
    if ($idx -lt 0) {
        return
    }
    Remove-Item -LiteralPath $full -Force -ErrorAction SilentlyContinue
    $script:WorkLockStack.RemoveAt($idx) | Out-Null
}

#endregion

#region cycles and merges

function Get-OpenCycles {
    param([Parameter(Mandatory)][string]$Repository)

    $base = Join-Path $Repository '.xagent' 'light-cycle'
    if (-not (Test-Path -LiteralPath $base)) {
        return
    }

    $items = [System.Collections.Generic.List[object]]::new()
    foreach ($dir in @(Get-ChildItem -LiteralPath $base -Directory | Sort-Object Name)) {
        $folder = $dir.Name
        $jsonPath = Join-Path $dir.FullName 'cycle.json'
        if (-not (Test-Path -LiteralPath $jsonPath)) {
            continue
        }

        try {
            $text = [IO.File]::ReadAllText($jsonPath)
            $obj = $text | ConvertFrom-Json
            if ($null -eq $obj) {
                throw 'not an object'
            }

            $phaseProp = $obj.PSObject.Properties['phase']
            if ($null -eq $phaseProp -or $phaseProp.Value -isnot [string]) {
                throw 'missing or invalid phase'
            }
            $phase = $phaseProp.Value
            if ($phase -ceq 'merged' -or $phase -ceq 'stopped') {
                continue
            }

            $nameProp = $obj.PSObject.Properties['name']
            $name = $folder
            if ($null -ne $nameProp -and $nameProp.Value -is [string] -and $nameProp.Value.Length -gt 0) {
                $name = $nameProp.Value
            }

            $branch = $null
            $branchProp = $obj.PSObject.Properties['branch']
            if ($null -ne $branchProp) {
                $branch = $branchProp.Value
            }

            $items.Add([pscustomobject]@{ name = $name; phase = $phase; branch = $branch }) | Out-Null
        } catch {
            $items.Add([pscustomobject]@{ name = $folder; phase = 'unreadable'; branch = $null }) | Out-Null
        }
    }

    return $items.ToArray()
}

function Invoke-MergeNoFfOrAbort {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Branch,
        [Parameter(Mandatory)][string]$Message,
        [string]$Trailer
    )

    if ([string]::IsNullOrWhiteSpace($Trailer)) {
        $out = & git -C $Repository merge --no-ff -m $Message $Branch 2>&1
    } else {
        $out = & git -C $Repository merge --no-ff -m $Message -m $Trailer $Branch 2>&1
    }

    if ($LASTEXITCODE -ne 0) {
        $conflictFiles = @()
        try {
            $conflictFiles = @(& git -C $Repository diff --name-only --diff-filter=U 2>&1)
            if ($LASTEXITCODE -ne 0) {
                $conflictFiles = @()
            }
        } catch { }

        & git -C $Repository rev-parse -q --verify MERGE_HEAD 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            & git -C $Repository merge --abort 2>&1 | Out-Null
        }

        $msg = ($out | Out-String).Trim()
        return [pscustomobject]@{ ok = $false; conflicts = $conflictFiles; output = $msg }
    }

    $mergeSha = @(& git -C $Repository rev-parse HEAD)[0]
    return [pscustomobject]@{ ok = $true; mergeSha = $mergeSha }
}

function Test-CycleName([string]$Name) {
    return ($Name -cmatch '^[a-z0-9][a-z0-9-]{0,23}$')
}

#endregion

#region off-checkout commit

function Invoke-FeatureCommit {
    param(
        [string]$Repository,
        [string]$Message,
        [string[]]$Paths
    )
    Invoke-GitRepo $Repository 'add' '--' @Paths | Out-Null
    $msg = Limit-CommitMessage $Message
    Invoke-GitRepo $Repository 'commit' '-m' $msg '--' @Paths | Out-Null
    return @(Invoke-GitRepo $Repository 'rev-parse' 'HEAD')[0]
}

function Get-TempWorktreeRoot {
    param([string]$Repository)
    $full = [IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $leaf = Split-Path $full -Leaf
    $parent = Split-Path $full -Parent
    return (Join-Path $parent "$leaf.xagent")
}

# git dies with '$GIT_DIR' too big when a worktree's git dir exceeds PATH_MAX-40
# (220 on Windows). A drive alias of the same directory keeps the id under that limit.
function Get-GitWorktreeSafeRepository {
    param([string]$Repository)
    $full = [IO.Path]::GetFullPath($Repository).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $nameLen = ("tmp-$PID-" + ('0' * 32)).Length
    $overhead = '.git\worktrees\'.Length + $nameLen
    if (($full.Length + 1 + $overhead) -le 220) { return $full }

    $markerOut = @(& git -C $full rev-parse --path-format=absolute --git-common-dir 2>$null)
    if ($LASTEXITCODE -ne 0 -or -not $markerOut) { return $full }
    $markerKey = "$($markerOut[0])".Trim().Replace('/', '\').TrimEnd('\').ToUpperInvariant()
    $best = $full
    $root = [IO.Path]::GetPathRoot($full)
    $relative = $full.Substring($root.Length)
    $parts = @($relative.Split('\', [StringSplitOptions]::RemoveEmptyEntries))
    $drives = @()
    try { $drives = @([IO.DriveInfo]::GetDrives()) } catch { return $full }
    foreach ($drive in $drives) {
        if (-not $drive.IsReady) { continue }
        $driveRoot = $drive.Name.TrimEnd('\')
        if ($driveRoot -eq $root.TrimEnd('\')) { continue }
        for ($i = 0; $i -lt $parts.Count; $i++) {
            $suffix = [string]::Join('\', $parts[$i..($parts.Count - 1)])
            $candidate = Join-Path $drive.Name $suffix
            $candidate = $candidate.TrimEnd('\')
            if ($candidate.Length -ge $best.Length) { continue }
            if (($candidate.Length + 1 + $overhead) -gt 220) { continue }
            if (-not (Test-Path -LiteralPath $candidate -PathType Container)) { continue }
            $common = @(& git -C $candidate rev-parse --path-format=absolute --git-common-dir 2>$null)
            if ($LASTEXITCODE -ne 0 -or -not $common) { continue }
            $key = "$($common[0])".Trim().Replace('/', '\').TrimEnd('\').ToUpperInvariant()
            if ($key -eq $markerKey) { $best = $candidate }
        }
    }
    return $best
}

function Test-TempWorktreePidLive {
    param([int]$ProcessId)
    if ($ProcessId -le 0) { return $false }
    $proc = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
    return ($null -ne $proc)
}

function Remove-OneTempWorktree {
    param(
        [string]$Repository,
        [string]$WorktreePath
    )
    if ([string]::IsNullOrWhiteSpace($WorktreePath)) { return }
    & git -C $Repository worktree remove --force -- $WorktreePath 2>&1 | Out-Null
    if (Test-Path -LiteralPath $WorktreePath) {
        Remove-Item -LiteralPath $WorktreePath -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Clear-DeadTempWorktrees {
    param([string]$Repository)
    $root = Get-TempWorktreeRoot $Repository
    if (Test-Path -LiteralPath $root) {
        foreach ($dir in @(Get-ChildItem -LiteralPath $root -Directory -Filter 'tmp-*' -ErrorAction SilentlyContinue)) {
            if ($dir.Name -notmatch '^tmp-(\d+)-') { continue }
            $procId = 0
            if (-not [int]::TryParse($Matches[1], [ref]$procId)) { continue }
            if (Test-TempWorktreePidLive $procId) { continue }
            Remove-OneTempWorktree -Repository $Repository -WorktreePath $dir.FullName
        }
    }
    & git -C $Repository worktree prune 2>&1 | Out-Null
}

function New-TempWorktree {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Commitish
    )
    $Repository = Get-GitWorktreeSafeRepository $Repository
    Clear-DeadTempWorktrees -Repository $Repository
    $root = Get-TempWorktreeRoot $Repository
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    $name = "tmp-$PID-" + [guid]::NewGuid().ToString('N')
    $path = Join-Path $root $name
    Invoke-GitRepo $Repository 'worktree' 'add' '--detach' '--' $path $Commitish | Out-Null
    return $path
}

function Remove-TempWorktree {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Path
    )
    $Repository = Get-GitWorktreeSafeRepository $Repository
    Remove-OneTempWorktree -Repository $Repository -WorktreePath $Path
    & git -C $Repository worktree prune 2>&1 | Out-Null
}

function Assert-RepoRelativeCommitPath {
    param([string]$RelativePath)
    $bad = $false
    if ([string]::IsNullOrEmpty($RelativePath)) {
        $bad = $true
    } elseif ($RelativePath.Contains('\')) {
        $bad = $true
    } elseif ($RelativePath -ceq '.git' -or $RelativePath.StartsWith('.git/', [StringComparison]::Ordinal)) {
        $bad = $true
    } elseif ([IO.Path]::IsPathRooted($RelativePath)) {
        $bad = $true
    } else {
        foreach ($seg in $RelativePath.Split('/')) {
            if ($seg -ceq '..') { $bad = $true; break }
        }
    }
    if ($bad) { throw "invalid path: $RelativePath" }
}

function Test-BranchExists {
    param([string]$Repository, [string]$Branch)
    & git -C $Repository show-ref --verify --quiet "refs/heads/$Branch" 2>&1 | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Test-BranchEntryExists {
    param([string]$Repository, [string]$Branch, [string]$RelativePath)
    & git -C $Repository cat-file -e "${Branch}:${RelativePath}" 2>&1 | Out-Null
    return ($LASTEXITCODE -eq 0)
}

function Test-BranchBlobMatchesFile {
    param(
        [string]$Repository,
        [string]$Branch,
        [string]$RelativePath,
        [string]$SourceFile
    )
    $blobOut = @(& git -C $Repository rev-parse --verify --quiet "${Branch}:${RelativePath}" 2>&1)
    if ($LASTEXITCODE -ne 0) { return $false }
    $blob = $null
    foreach ($line in $blobOut) {
        $text = "$line".Trim()
        if ($text -match '^[0-9a-f]{40}$') { $blob = $text }
    }
    if (-not $blob) { return $false }
    $hashOut = @(& git -C $Repository hash-object --no-filters -- $SourceFile 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "git hash-object --no-filters: $hashOut" }
    $fileHash = $null
    foreach ($line in $hashOut) {
        $text = "$line".Trim()
        if ($text -match '^[0-9a-f]{40}$') { $fileHash = $text }
    }
    if (-not $fileHash) { throw "git hash-object --no-filters: $hashOut" }
    return ($blob -ceq $fileHash)
}

function Test-PathHasUncommittedChanges {
    param([string]$Repository, [string]$RelativePath)
    & git -C $Repository diff --quiet -- $RelativePath 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 1) { return $true }
    if ($LASTEXITCODE -ne 0) { throw "git diff --quiet -- ${RelativePath}" }
    & git -C $Repository diff --cached --quiet -- $RelativePath 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 1) { return $true }
    if ($LASTEXITCODE -ne 0) { throw "git diff --cached --quiet -- ${RelativePath}" }
    # An untracked (or ignored) file at the path is the user's work too: never overwrite it.
    $extra = @(& git -C $Repository status --porcelain --ignored --untracked-files=all -- $RelativePath 2>$null)
    if ($LASTEXITCODE -ne 0) { throw "git status --porcelain -- ${RelativePath}" }
    if (@($extra | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }).Count -gt 0) { return $true }
    return $false
}

function ConvertTo-WorktreeKey {
    param([string]$PathText)
    if ([string]::IsNullOrWhiteSpace($PathText)) { return '' }
    $text = $PathText.Trim().TrimEnd("`r")
    if ($text.Length -ge 2 -and $text.StartsWith('"') -and $text.EndsWith('"')) {
        $text = $text.Substring(1, $text.Length - 2) -replace '\\(.)', '$1'
    }
    try {
        $full = [IO.Path]::GetFullPath($text)
    } catch {
        $full = $text
    }
    return $full.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar).ToUpperInvariant()
}

function Get-OtherCheckoutPath {
    param([string]$Repository, [string]$Branch)
    $currentRaw = "$(@(Invoke-GitRepo $Repository 'rev-parse' '--show-toplevel')[0])".Trim()
    $current = ConvertTo-WorktreeKey $currentRaw
    $wanted = "refs/heads/$Branch"
    $lines = @(& git -C $Repository worktree list --porcelain 2>&1)
    $wt = $null
    $branchRef = $null
    $saw = $false
    foreach ($lineObj in $lines) {
        $line = "$lineObj".TrimEnd("`r")
        if ([string]::IsNullOrWhiteSpace($line)) {
            if ($saw -and $branchRef -ceq $wanted) {
                if ((ConvertTo-WorktreeKey $wt) -cne $current) { return $wt }
            }
            $wt = $null
            $branchRef = $null
            $saw = $false
            continue
        }
        if ($line.StartsWith('worktree ', [StringComparison]::Ordinal)) {
            if ($saw -and $branchRef -ceq $wanted) {
                if ((ConvertTo-WorktreeKey $wt) -cne $current) { return $wt }
            }
            $wt = $line.Substring(9).Trim()
            $branchRef = $null
            $saw = $true
        } elseif ($line.StartsWith('branch ', [StringComparison]::Ordinal)) {
            $branchRef = $line.Substring(7).Trim()
        }
    }
    if ($saw -and $branchRef -ceq $wanted) {
        if ((ConvertTo-WorktreeKey $wt) -cne $current) { return $wt }
    }
    return $null
}

function Copy-FileIntoTree {
    param(
        [string]$Root,
        [string]$RelativePath,
        [string]$SourceFile
    )
    if (-not (Test-Path -LiteralPath $SourceFile -PathType Leaf)) {
        throw "source file not found: $SourceFile"
    }
    $rootFull = [IO.Path]::GetFullPath($Root).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $relNative = $RelativePath.Replace('/', [IO.Path]::DirectorySeparatorChar)
    $dest = [IO.Path]::GetFullPath((Join-Path $rootFull $relNative))
    $rootPrefix = $rootFull + [IO.Path]::DirectorySeparatorChar
    $inside = $dest.StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase)
    if (-not $inside) { throw "invalid path: $RelativePath" }
    $parent = [IO.Path]::GetDirectoryName($dest)
    if (-not [string]::IsNullOrEmpty($parent) -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    [IO.File]::Copy($SourceFile, $dest, $true)
}

function Update-BranchCompareAndSwap {
    param(
        [string]$Repository,
        [string]$Branch,
        [string]$New,
        [string]$Old,
        [string]$Message
    )
    $out = @(& git -C $Repository update-ref -m $Message "refs/heads/$Branch" $New $Old 2>&1)
    $code = $LASTEXITCODE
    $text = ((@($out) | ForEach-Object { "$_" }) -join "`n").Trim()
    $moved = ($code -ne 0 -and $text -match 'but expected')
    return [pscustomobject]@{ Ok = ($code -eq 0); Moved = [bool]$moved; Output = $text }
}

function New-AddFilesResult {
    param(
        [string]$Branch,
        [string]$Commit,
        [string]$Checkout,
        [bool]$Unchanged
    )
    return [pscustomobject]@{
        branch    = $Branch
        commit    = $Commit
        checkout  = $Checkout
        unchanged = $Unchanged
    }
}

# BeforeUpdateRef is test-only. It is invoked once per attempt, immediately before
# update-ref, so a test can move the branch and exercise the compare-and-swap retry.
function Add-FilesToBranch {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$Branch,
        [string]$Path,
        [Parameter(Mandatory)][string]$From,
        [Parameter(Mandatory)][string]$Message,
        [switch]$Replace,
        [scriptblock]$BeforeUpdateRef
    )
    Assert-RepoRelativeCommitPath $Path
    $Repository = Get-GitWorktreeSafeRepository $Repository
    $sourceFull = [IO.Path]::GetFullPath($From)
    $checkout = "$(@(Invoke-GitRepo $Repository 'rev-parse' '--abbrev-ref' 'HEAD')[0])".Trim()

    for ($attempt = 1; $attempt -le 3; $attempt++) {
        if (-not (Test-BranchExists -Repository $Repository -Branch $Branch)) {
            throw "no branch $Branch"
        }
        $exists = Test-BranchEntryExists -Repository $Repository -Branch $Branch -RelativePath $Path
        if ($exists -and -not $Replace) {
            throw "$Path already on $Branch"
        }
        if ($exists -and $Replace -and (Test-BranchBlobMatchesFile -Repository $Repository -Branch $Branch -RelativePath $Path -SourceFile $sourceFull)) {
            $tip = "$(@(Invoke-GitRepo $Repository 'rev-parse' "refs/heads/$Branch")[0])".Trim()
            return (New-AddFilesResult -Branch $Branch -Commit $tip -Checkout $checkout -Unchanged $true)
        }
        if ($checkout -ceq $Branch) {
            if (Test-PathHasUncommittedChanges -Repository $Repository -RelativePath $Path) {
                throw "$Path has uncommitted changes"
            }
            Copy-FileIntoTree -Root $Repository -RelativePath $Path -SourceFile $sourceFull
            $sha = "$(Invoke-FeatureCommit -Repository $Repository -Message $Message -Paths @($Path))".Trim()
            return (New-AddFilesResult -Branch $Branch -Commit $sha -Checkout $checkout -Unchanged $false)
        }
        $other = Get-OtherCheckoutPath -Repository $Repository -Branch $Branch
        if ($other) {
            throw "$Branch is checked out in another worktree: $other"
        }

        $old = "$(@(Invoke-GitRepo $Repository 'rev-parse' "refs/heads/$Branch")[0])".Trim()
        $wtPath = $null
        try {
            $wtPath = New-TempWorktree -Repository $Repository -Commitish $old
            Copy-FileIntoTree -Root $wtPath -RelativePath $Path -SourceFile $sourceFull
            Invoke-GitRepo $wtPath 'add' '--' $Path | Out-Null
            Invoke-GitRepo $wtPath 'commit' '-m' $Message '--' $Path | Out-Null
            $new = "$(@(Invoke-GitRepo $wtPath 'rev-parse' 'HEAD')[0])".Trim()
            if ($null -ne $BeforeUpdateRef) { & $BeforeUpdateRef }
            $cas = Update-BranchCompareAndSwap -Repository $Repository -Branch $Branch -New $new -Old $old -Message $Message
            if ($cas.Ok) {
                return (New-AddFilesResult -Branch $Branch -Commit $new -Checkout $checkout -Unchanged $false)
            }
            if (-not $cas.Moved) {
                throw "git update-ref refs/heads/${Branch}: $($cas.Output)"
            }
        } finally {
            if (-not [string]::IsNullOrWhiteSpace($wtPath)) {
                Remove-TempWorktree -Repository $Repository -Path $wtPath
            }
        }
    }
    throw "$Branch moved 3 times during the commit; try again"
}

#endregion

Export-ModuleMember -Function Invoke-GitRepo, Ensure-XagentExclude, Test-TreeClean, Get-FeatureBranchNames, Get-FeatureJsonFromRef, Get-FeatureBase, Test-MergeBaseIsAncestor, Test-CommitIsAncestor, Get-EffectiveStage, Get-FeatureList, Get-InProgressFeatures, Get-RecordedBaseBranches, Get-UndeliveredBaseCommits, Get-DocClaims, Resolve-BaseBranch, Resolve-MergeTarget, Test-FeatureName, Normalize-ScopePath, Convert-ScopeGlobToRegex, Test-PathInScope, Test-MergeBlockingPorcelainLine, Test-CachePath, Limit-CommitMessage, New-TaskTestWrapper, Get-VerifySandboxProcessStartInfo, Get-DelegateSandboxJsonFromStdout, ConvertFrom-DelegateSandboxResult, Resolve-Repository, Enter-WorkLock, Exit-WorkLock, Get-OpenCycles, Invoke-MergeNoFfOrAbort, Test-CycleName, New-TempWorktree, Remove-TempWorktree, Add-FilesToBranch, Invoke-FeatureCommit
