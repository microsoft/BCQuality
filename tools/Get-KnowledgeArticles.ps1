<#
.SYNOPSIS
    Reads a bounded prefix of exact article or sample paths without altering bodies.
.DESCRIPTION
    The UTF-8 byte size bound covers the complete serialized JSON plus its output
    newline. A body that cannot fit fails explicitly; it is never summarized or
    truncated. Samples are loaded only with -Samples and must be linked by their
    sibling article using READ's exact link convention.

    -Snapshot is continuation-only. Omit it when requesting a new chunk of paths;
    to continue an incomplete page, pass that page's continuation.snapshot with
    its remainingPaths. A Search-Knowledge catalog snapshot is always rejected.

    Discovery measurement is opt-in: when BCQUALITY_DISCOVERY_TRACE names an
    absolute .jsonl path, each successful call also appends one trace record
    (requested, delivered and remaining paths with byte counts and hashes,
    never bodies). Standard output is unchanged.
.PARAMETER BCQualityRoot
    BCQuality root that contains the prepared knowledge-index.json. Defaults to
    the parent of this tools folder.
.PARAMETER Paths
    One chunk of exact catalog paths (at most MaxArticles), copied unchanged from
    Search-Knowledge rows. With -Samples, exact sibling sample paths instead.
.PARAMETER MaxArticles
    Largest number of paths accepted in one chunk (1-8, default 8). Split a
    longer worklist into stable chunks; never pass more paths than this.
.PARAMETER MaxBytes
    Byte bound for the serialized page (1024-16000, default 16000). Bodies that
    do not fit move to remainingPaths; they are never truncated.
.PARAMETER EnabledLayers
    Layers the request may read: microsoft, community, custom.
.PARAMETER IndexPath
    Prepared index to read. Defaults to knowledge-index.json under BCQualityRoot.
.PARAMETER Snapshot
    Continuation only. Omit it when requesting a new chunk of paths. To continue
    an incomplete page, pass that Get-KnowledgeArticles page's
    continuation.snapshot together with its remainingPaths as -Paths. The
    snapshot or continuation.snapshot of a Search-Knowledge catalog page is a
    different value and is always rejected here.
.PARAMETER Samples
    Read exact sample paths linked from their sibling article instead of
    article bodies.
.EXAMPLE
    $page = & .\tools\Get-KnowledgeArticles.ps1 -Paths $chunk | ConvertFrom-Json

    Requests a new chunk of exact paths. No -Snapshot is passed.
.EXAMPLE
    $page = & .\tools\Get-KnowledgeArticles.ps1 -Paths @($page.remainingPaths) -Snapshot $page.continuation.snapshot | ConvertFrom-Json

    Continues the same chunk while $page.complete is false.
#>
#requires -Version 7.2
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()] [string] $BCQualityRoot = (Split-Path $PSScriptRoot -Parent),
    [Parameter(Mandatory)] [ValidateNotNullOrEmpty()] [string[]] $Paths,
    [ValidateRange(1, 8)] [int] $MaxArticles = 8,
    [ValidateRange(1024, 16000)] [int] $MaxBytes = 16000,
    [ValidateSet('microsoft', 'community', 'custom')]
    [AllowEmptyCollection()] [string[]] $EnabledLayers = @('microsoft', 'community', 'custom'),
    [string] $IndexPath,
    [ValidatePattern('^[a-f0-9]{64}$')] [string] $Snapshot,
    [switch] $Samples
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Knowledge-Retrieval.ps1')
. (Join-Path $PSScriptRoot 'Bounded-Results.ps1')
. (Join-Path $PSScriptRoot 'Discovery-Trace.ps1')

$tracePath = $null
$tracePath = Get-DiscoveryTracePath
trap {
    $failedKind = if ($Samples) { 'samples' } else { 'articles' }
    Write-DiscoveryFailureTrace -Path $tracePath -Tool 'articles' -Request ([ordered]@{
        kind = $failedKind
        requested = @($Paths)
    }) -ErrorRecord $_
    break
}
$BCQualityRoot = Resolve-KnowledgeRoot $BCQualityRoot
if (-not $IndexPath) {
    $IndexPath = Join-Path $BCQualityRoot 'knowledge-index.json'
}
if ($Paths.Count -gt $MaxArticles) {
    throw "Paths count $($Paths.Count) exceeds MaxArticles=$MaxArticles. Split the worklist into stable chunks of at most $MaxArticles exact paths."
}
if ($null -eq $EnabledLayers) {
    throw 'EnabledLayers must be an array.'
}
if (@($EnabledLayers | Where-Object { $_ -cnotin @('microsoft', 'community', 'custom') }).Count -or
    @($EnabledLayers | Group-Object -CaseSensitive | Where-Object Count -gt 1).Count) {
    throw 'EnabledLayers must contain unique canonical lowercase layer names.'
}

$recovery = "Run Entry preparation once before dispatch, or use READ's bounded native-file fallback. Do not rebuild in a leaf."
$preparedIndex = Read-PreparedKnowledgeIndex -IndexPath $IndexPath -Recovery $recovery
$index = $preparedIndex.index
$byPath = $preparedIndex.byPath
$unrestricted = $index.enabledLayers.Count -eq 0 -or
    ($index.enabledLayers.Count -eq 1 -and $null -eq $index.enabledLayers[0])
$indexedLayers = @(
    if ($unrestricted) { 'microsoft', 'community', 'custom' } else { $index.enabledLayers }
)
if (@($EnabledLayers | Where-Object { $_ -cnotin $indexedLayers }).Count) {
    throw "Index layer coverage does not cover EnabledLayers. $recovery"
}

$resolved = [Collections.Generic.List[string]]::new()
$records = [Collections.Generic.List[object]]::new()
$seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$articleTexts = [Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
$sampleContents = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
foreach ($path in $Paths) {
    $kind = if ($Samples) { 'sample' } else { 'article' }
    $fullPath = Resolve-KnowledgePath -Root $BCQualityRoot -Path $path -Kind $kind
    if ($path.Split('/')[0] -cnotin $EnabledLayers) {
        throw "Layer disabled for path: $path"
    }
    if (-not $seen.Add($path)) {
        throw "Duplicate requested path: $path"
    }
    if ($Samples) {
        $articlePath = $path -replace '\.(good|bad)\.[a-z0-9]+$', '.md'
        if (-not $byPath.ContainsKey($articlePath)) {
            throw "Sample article is absent from the prepared index: $articlePath"
        }
        $fullArticlePath = Resolve-KnowledgePath -Root $BCQualityRoot -Path $articlePath
        if (-not $articleTexts.ContainsKey($articlePath)) {
            $articleContent = Read-KnowledgeText -Path $fullArticlePath
            if ($articleContent.sha256 -cne $byPath[$articlePath].sourceSha256) {
                throw "Selected article hash does not match the prepared index: $articlePath"
            }
            $articleTexts.Add($articlePath, $articleContent.text)
        }
        Assert-SampleLink -ArticleText $articleTexts[$articlePath] -SamplePath $fullPath
        $sampleContent = Read-KnowledgeText -Path $fullPath
        $sampleContents.Add($path, $sampleContent)
        $records.Add([ordered]@{
            path = $path
            articlePath = $articlePath
            articleSha256 = $byPath[$articlePath].sourceSha256
            sampleSha256 = $sampleContent.sha256
            sampleBytes = $sampleContent.bytes
        })
    }
    else {
        if (-not $byPath.ContainsKey($path)) {
            throw "Selected article is absent from the prepared index: $path"
        }
        $records.Add([ordered]@{
            path = $path
            expectedSha256 = $byPath[$path].sourceSha256
        })
    }
    $resolved.Add($fullPath)
}

$requestSnapshot = Get-ResultSnapshot -Value ([ordered]@{
    root = $BCQualityRoot
    preparedIndexSha256 = $preparedIndex.content.sha256
    kind = if ($Samples) { 'samples' } else { 'articles' }
    enabledLayers = @($EnabledLayers)
    files = @($records)
})
if ($Snapshot -and $Snapshot -cne $requestSnapshot) {
    throw ('Article snapshot changed or does not belong to this exact path batch. ' +
        '-Snapshot only continues a Get-KnowledgeArticles page: pass that page''s continuation.snapshot with its remainingPaths as -Paths. ' +
        'Omit -Snapshot when requesting a new chunk; a Search-Knowledge catalog snapshot is never valid here. ' +
        'If you were continuing a chunk, discard its partial results and request the chunk again without -Snapshot.')
}

$articles = [Collections.Generic.List[object]]::new()
function ConvertTo-BatchJson {
    param([int] $ReadCount)

    $remaining = @(
        if ($ReadCount -lt $Paths.Count) {
            $Paths[$ReadCount..($Paths.Count - 1)]
        }
    )
    $remainingRecords = @(
        if ($ReadCount -lt $records.Count) {
            $records[$ReadCount..($records.Count - 1)]
        }
    )
    $continuation = if ($remaining.Count) {
        [ordered]@{
            snapshot = Get-ResultSnapshot -Value ([ordered]@{
                root = $BCQualityRoot
                preparedIndexSha256 = $preparedIndex.content.sha256
                kind = if ($Samples) { 'samples' } else { 'articles' }
                enabledLayers = @($EnabledLayers)
                files = $remainingRecords
            })
        }
    }
    else {
        $null
    }
    return [ordered]@{
        version = 1
        kind = if ($Samples) { 'samples' } else { 'articles' }
        snapshot = $requestSnapshot
        requestedCount = $Paths.Count
        returnedCount = $ReadCount
        complete = ($ReadCount -eq $Paths.Count)
        articles = @($articles)
        remainingPaths = $remaining
        continuation = $continuation
    } | ConvertTo-Json -Depth 8 -Compress
}

$json = ''
for ($i = 0; $i -lt [Math]::Min($MaxArticles, $Paths.Count); $i++) {
    $content = if ($Samples) {
        $sampleContents[$Paths[$i]]
    }
    else {
        Read-KnowledgeText -Path $resolved[$i]
    }
    if (-not $Samples -and $content.sha256 -cne $records[$i].expectedSha256) {
        throw "Selected article hash does not match the prepared index: $($Paths[$i])"
    }
    $articles.Add([ordered]@{
        path = $Paths[$i]
        bytes = $content.bytes
        sha256 = $content.sha256
        body = $content.text
    })
    $next = ConvertTo-BatchJson -ReadCount ($i + 1)
    if ((Get-SerializedByteCount -Json $next) -gt $MaxBytes) {
        $articles.RemoveAt($articles.Count - 1)
        if ($i -eq 0) {
            throw "No complete body plus continuation fits MaxBytes=$MaxBytes at $($Paths[$i]). Use a smaller exact path batch or READ's bounded native-file fallback; never truncate."
        }
        break
    }
    $json = $next
}

if ($tracePath) {
    Write-DiscoveryTrace -Path $tracePath -Record ([ordered]@{
        v = 1
        tool = 'articles'
        preparedIndexSha256 = $preparedIndex.content.sha256
        kind = if ($Samples) { 'samples' } else { 'articles' }
        enabledLayers = @($EnabledLayers)
        snapshot = $requestSnapshot
        requested = @($Paths)
        delivered = @($articles | ForEach-Object {
            [ordered]@{ path = $_.path; bytes = $_.bytes; sha256 = $_.sha256 }
        })
        remaining = @(
            if ($articles.Count -lt $Paths.Count) {
                $Paths[$articles.Count..($Paths.Count - 1)]
            }
        )
        complete = ($articles.Count -eq $Paths.Count)
        bytes = Get-SerializedByteCount -Json $json
    })
}
$json
