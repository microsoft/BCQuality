<#
.SYNOPSIS
    Returns bounded pages of every domain/layer/READ-applicable catalog row.
.DESCRIPTION
    Consumes Entry's prepared index read-only. Results are never ranked, sampled,
    top-k limited, deduplicated by basename, or narrowed by query text. Omit an
    unknown task dimension; an explicit empty array is a known empty set.

    -ListDomains returns the complete, alphabetical domain directory instead: every
    domain with at least one enabled-layer, READ-applicable row, with its applicable
    and conditional counts. Use it to choose -Domain values; a -Domain absent from
    the prepared index returns an empty page and a warning on the error stream.

    -Offset and -Snapshot only continue an incomplete page of the same request.
    A catalog snapshot is never passed to Get-KnowledgeArticles.

    Discovery measurement is opt-in: when BCQUALITY_DISCOVERY_TRACE names an
    absolute .jsonl path, each successful page also appends one trace record
    (paths, applicability, counts, bytes). Standard output is unchanged.
.PARAMETER BCQualityRoot
    BCQuality root that contains the prepared knowledge-index.json. Defaults to
    the parent of this tools folder.
.PARAMETER Domain
    One domain name taken from the -ListDomains directory.
.PARAMETER ListDomains
    Returns the complete domain directory instead of a catalog.
.PARAMETER EnabledLayers
    Layers the request may read: microsoft, community, custom.
.PARAMETER BCVersion
    Known target Business Central major version. Omit when unknown.
.PARAMETER Technologies
    Known target technologies, for example al. Omit when unknown.
.PARAMETER Countries
    Known target countries. Omit when unknown.
.PARAMETER ApplicationAreas
    Known target application areas. Omit when unknown.
.PARAMETER ExcludeConditional
    Omits rows whose applicability depends on an unknown dimension.
.PARAMETER IndexPath
    Prepared index to read. Defaults to knowledge-index.json under BCQualityRoot.
.PARAMETER MaxBytes
    Byte bound for one serialized page (1024-16000, default 16000).
.PARAMETER Offset
    Continuation only: continuation.offset of the previous page of this request.
.PARAMETER Snapshot
    Continuation only: continuation.snapshot of the previous page of this same
    request, passed with -Offset while complete is false. Omit it on the first
    page. Catalog snapshots are never passed to Get-KnowledgeArticles.
.EXAMPLE
    & .\tools\Search-Knowledge.ps1 -ListDomains -Technologies @('al')
.EXAMPLE
    $page = & .\tools\Search-Knowledge.ps1 -Domain performance -Technologies @('al') | ConvertFrom-Json

    While $page.complete is false, repeat the same request with
    -Offset $page.continuation.offset -Snapshot $page.continuation.snapshot.
#>
#requires -Version 7.2
[CmdletBinding(DefaultParameterSetName = 'Catalog')]
param(
    [ValidateNotNullOrEmpty()] [string] $BCQualityRoot = (Split-Path $PSScriptRoot -Parent),
    [Parameter(Mandatory, ParameterSetName = 'Catalog')] [ValidateNotNullOrEmpty()]
    [ValidateScript({ -not [string]::IsNullOrWhiteSpace($_) })] [string] $Domain,
    [Parameter(Mandatory, ParameterSetName = 'Domains')] [switch] $ListDomains,
    [ValidateSet('microsoft', 'community', 'custom')]
    [AllowEmptyCollection()] [string[]] $EnabledLayers = @('microsoft', 'community', 'custom'),
    [ValidateRange(1, 2147483647)] [int] $BCVersion,
    [AllowEmptyCollection()] [string[]] $Technologies,
    [AllowEmptyCollection()] [string[]] $Countries,
    [AllowEmptyCollection()] [string[]] $ApplicationAreas,
    [switch] $ExcludeConditional,
    [string] $IndexPath,
    [ValidateRange(1024, 16000)] [int] $MaxBytes = 16000,
    [ValidateRange(0, 2147483647)] [int] $Offset = 0,
    [ValidatePattern('^[a-f0-9]{64}$')] [string] $Snapshot
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Knowledge-Retrieval.ps1')
. (Join-Path $PSScriptRoot 'Bounded-Results.ps1')
. (Join-Path $PSScriptRoot 'Discovery-Trace.ps1')

$tracePath = $null
$tracePath = Get-DiscoveryTracePath
trap {
    $failedRequest = [ordered]@{ offset = $Offset }
    if ($ListDomains) { $failedTool = 'domains' } else { $failedTool = 'catalog'; $failedRequest.domain = $Domain }
    Write-DiscoveryFailureTrace -Path $tracePath -Tool $failedTool -Request $failedRequest -ErrorRecord $_
    break
}
$BCQualityRoot = Resolve-KnowledgeRoot $BCQualityRoot
if (-not $IndexPath) {
    $IndexPath = Join-Path $BCQualityRoot 'knowledge-index.json'
}
if ($null -eq $EnabledLayers) {
    throw 'EnabledLayers must be an array; use an empty array to disable all layers.'
}
if (@($EnabledLayers | Where-Object { $_ -cnotin @('microsoft', 'community', 'custom') }).Count -or
    @($EnabledLayers | Group-Object -CaseSensitive | Where-Object Count -gt 1).Count) {
    throw 'EnabledLayers must contain unique canonical lowercase layer names.'
}

$context = [ordered]@{}
foreach ($pair in @(
    @('BCVersion', 'bc-version'),
    @('Technologies', 'technologies'),
    @('Countries', 'countries'),
    @('ApplicationAreas', 'application-area')
)) {
    if (-not $PSBoundParameters.ContainsKey($pair[0])) {
        continue
    }
    $value = $PSBoundParameters[$pair[0]]
    if ($null -eq $value) {
        throw "Omit unknown context; do not pass null for $($pair[0])."
    }
    if ($pair[0] -ne 'BCVersion') {
        foreach ($entry in $value) {
            if ([string]::IsNullOrWhiteSpace($entry) -or $entry -cne $entry.Trim()) {
                throw "Invalid context value for $($pair[0]): '$entry'"
            }
        }
    }
    $context[$pair[1]] = $value
}
if ($context.Contains('technologies') -and $context['technologies'] -ccontains 'all') {
    throw "Technologies has no 'all' sentinel. Omit unknown context."
}

$recovery = "Run Entry preparation once before dispatch, or use READ's path-discovery fallback. Do not rebuild in a leaf."
$preparedIndex = Read-PreparedKnowledgeIndex -IndexPath $IndexPath -Recovery $recovery
$index = $preparedIndex.index
$indexContent = $preparedIndex.content
$byPath = $preparedIndex.byPath
$paths = $preparedIndex.paths

# The v1 generator historically serialized an omitted EnabledLayers parameter as [null].
$unrestricted = $index.enabledLayers.Count -eq 0 -or
    ($index.enabledLayers.Count -eq 1 -and $null -eq $index.enabledLayers[0])
$indexedLayers = @(
    if ($unrestricted) {
        'microsoft', 'community', 'custom'
    }
    else {
        $index.enabledLayers
    }
)
if (@($indexedLayers | Where-Object { $_ -cnotin @('microsoft', 'community', 'custom') }).Count -or
    @($indexedLayers | Group-Object -CaseSensitive | Where-Object Count -gt 1).Count -or
    @($EnabledLayers | Where-Object { $_ -cnotin $indexedLayers }).Count) {
    throw "Index layer coverage does not cover EnabledLayers. $recovery"
}

foreach ($path in $paths) {
    $row = $byPath[$path]
    if ($row.layer -cnotin $indexedLayers) {
        throw "Index row layer is outside index coverage: $path. $recovery"
    }
    $problem = Get-KnowledgeMetadataProblem -Row $row
    if ($problem) {
        throw "Malformed knowledge index row at ${path}: $problem. $recovery"
    }
}

$defaults = [ordered]@{
    'bc-version' = @('all')
    technologies = @('al')
    countries = @('w1')
    'application-area' = @('all')
}
$candidates = [Collections.Generic.List[object]]::new()
$candidateDomains = [Collections.Generic.List[string]]::new()
$excluded = [Collections.Generic.List[object]]::new()
foreach ($path in $paths) {
    $row = $byPath[$path]
    if (-not $ListDomains -and $row.domain -cne $Domain) {
        continue
    }

    $unknown = [Collections.Generic.List[string]]::new()
    $matchesContext = $true
    foreach ($field in $defaults.Keys) {
        $values = $row[$field]
        if ($field -eq 'bc-version') {
            $values = @(Get-NormalizedKnowledgeVersions -Values $values)
        }
        $sentinel = switch ($field) {
            'bc-version' { 'all' }
            'countries' { 'w1' }
            'application-area' { 'all' }
            default { '' }
        }
        if ($sentinel -and $values -ccontains $sentinel) {
            continue
        }
        if (-not $context.Contains($field)) {
            $unknown.Add($field)
            continue
        }

        $target = $context[$field]
        $matched = $false
        if ($field -eq 'bc-version') {
            # Compare as bigint on both sides: metadata validation accepts bounds
            # wider than Int32, and an int left operand would coerce them down.
            $targetVersion = [bigint]$target
            if ($values.Count -eq 1 -and $values[0] -match '^(\d+)\.\.(\d+)?$') {
                $matched = $targetVersion -ge [bigint]::Parse($Matches[1]) -and
                    (-not $Matches[2] -or $targetVersion -le [bigint]::Parse($Matches[2]))
            }
            else {
                $matched = @($values | Where-Object { [bigint]::Parse($_) -eq $targetVersion }).Count -gt 0
            }
        }
        else {
            $matched = @($values | Where-Object { $target -ccontains $_ }).Count -gt 0
        }
        if (-not $matched) {
            $matchesContext = $false
            break
        }
    }
    if (-not $matchesContext -or ($ExcludeConditional -and $unknown.Count)) {
        continue
    }
    $null = Resolve-KnowledgePath -Root $BCQualityRoot -Path $path

    $candidate = [ordered]@{
        path = $path
        layer = $row.layer
        keywords = $row.keywords
        title = $row.title
        description = $row.description
    }
    foreach ($field in $defaults.Keys) {
        if (($row[$field] -join "`0") -cne ($defaults[$field] -join "`0")) {
            $candidate[$field] = $row[$field]
        }
    }
    $candidate.applicability = if ($unknown.Count) { 'conditional' } else { 'applicable' }
    $candidate.unknownDimensions = @($unknown)
    if ($row.layer -cin $EnabledLayers) {
        $candidates.Add($candidate)
        $candidateDomains.Add($row.domain)
    }
    else {
        $excluded.Add($candidate)
    }
}

$domainKnown = $ListDomains -or @($paths | Where-Object { $byPath[$_].domain -ceq $Domain }).Count -gt 0
if (-not $domainKnown) {
    Write-Warning "Domain '$Domain' is not in the prepared knowledge index; this page is empty. Run Search-Knowledge.ps1 -ListDomains for the valid domain names."
}

$header = [ordered]@{
    version = 2
    domain = $Domain
    context = $context
    enabledLayers = @($EnabledLayers)
    indexedLayers = @($indexedLayers)
    excludeConditional = [bool]$ExcludeConditional
    defaults = $defaults
    candidateCount = $candidates.Count
    excludedByConfigurationCount = $excluded.Count
}

function Get-CatalogSnapshot {
    param(
        [string] $PreparedIndexSha256,
        [Collections.IDictionary] $Request,
        [Collections.IDictionary] $Groups
    )

    $hash = [Security.Cryptography.IncrementalHash]::CreateHash(
        [Security.Cryptography.HashAlgorithmName]::SHA256
    )
    try {
        foreach ($value in @(
            $PreparedIndexSha256,
            (ConvertTo-Json -InputObject $Request -Depth 8 -Compress)
        )) {
            $hash.AppendData([Text.Encoding]::UTF8.GetBytes($value))
            $hash.AppendData([byte[]](10))
        }
        foreach ($groupName in $Groups.Keys) {
            $hash.AppendData([Text.Encoding]::UTF8.GetBytes("[$groupName]"))
            $hash.AppendData([byte[]](10))
            foreach ($row in $Groups[$groupName]) {
                $hash.AppendData([Text.Encoding]::UTF8.GetBytes(
                    (ConvertTo-Json -InputObject $row -Depth 8 -Compress)
                ))
                $hash.AppendData([byte[]](10))
            }
        }
        return [Convert]::ToHexString($hash.GetHashAndReset()).ToLowerInvariant()
    }
    finally {
        $hash.Dispose()
    }
}

if ($ListDomains) {
    $counts = [Collections.Generic.SortedDictionary[string, object]]::new([StringComparer]::Ordinal)
    for ($i = 0; $i -lt $candidates.Count; $i++) {
        $name = $candidateDomains[$i]
        if (-not $counts.ContainsKey($name)) {
            $counts[$name] = [ordered]@{ domain = $name; applicable = 0; conditional = 0 }
        }
        $counts[$name][$candidates[$i].applicability]++
    }
    $domainHeader = [ordered]@{
        version = 1
        kind = 'domains'
        context = $context
        enabledLayers = @($EnabledLayers)
        indexedLayers = @($indexedLayers)
        excludeConditional = [bool]$ExcludeConditional
        defaults = $defaults
        domainCount = $counts.Count
    }
    $domainGroups = [ordered]@{ domains = [Collections.Generic.List[object]]::new([object[]]@($counts.Values)) }
    $domainHeader.snapshot = Get-CatalogSnapshot -PreparedIndexSha256 $indexContent.sha256 -Request $domainHeader -Groups $domainGroups
    $domainJson = ConvertTo-BoundedPage -Header $domainHeader -Groups $domainGroups -Offset $Offset -Snapshot $Snapshot -MaxBytes $MaxBytes
    if ($tracePath) {
        $domainPage = $domainJson | ConvertFrom-Json -AsHashtable
        Write-DiscoveryTrace -Path $tracePath -Record ([ordered]@{
            v = 1
            tool = 'domains'
            preparedIndexSha256 = $indexContent.sha256
            context = $context
            enabledLayers = @($EnabledLayers)
            excludeConditional = [bool]$ExcludeConditional
            snapshot = $domainHeader.snapshot
            offset = $Offset
            returnedCount = $domainPage.returnedCount
            totalCount = $domainPage.totalCount
            complete = $domainPage.complete
            domains = @($domainPage.domains | ForEach-Object { $_.domain })
            bytes = Get-SerializedByteCount -Json $domainJson
        })
    }
    return $domainJson
}

$groups = [ordered]@{
    candidates = $candidates
    excludedByConfiguration = $excluded
}
$header.snapshot = Get-CatalogSnapshot -PreparedIndexSha256 $indexContent.sha256 -Request $header -Groups $groups

$json = ConvertTo-BoundedPage -Header $header -Groups $groups -Offset $Offset -Snapshot $Snapshot -MaxBytes $MaxBytes
if ($tracePath) {
    $page = $json | ConvertFrom-Json -AsHashtable
    Write-DiscoveryTrace -Path $tracePath -Record ([ordered]@{
        v = 1
        tool = 'catalog'
        preparedIndexSha256 = $indexContent.sha256
        domain = $Domain
        domainKnown = $domainKnown
        context = $context
        enabledLayers = @($EnabledLayers)
        excludeConditional = [bool]$ExcludeConditional
        snapshot = $header.snapshot
        offset = $Offset
        returnedCount = $page.returnedCount
        totalCount = $page.totalCount
        complete = $page.complete
        candidates = @($page.candidates | ForEach-Object {
            [ordered]@{
                path = $_.path
                applicability = $_.applicability
                unknownDimensions = @($_.unknownDimensions)
            }
        })
        excludedByConfiguration = @($page.excludedByConfiguration | ForEach-Object { $_.path })
        bytes = Get-SerializedByteCount -Json $json
    })
}
$json
