<#
.SYNOPSIS
    Validates lossless bounded catalog and exact-body retrieval.
#>
#requires -Version 7.2
[CmdletBinding()]
param(
    [string] $Root = (Resolve-Path (Join-Path $PSScriptRoot '..'))
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath $Root).Path

$generator = Join-Path $Root 'tools/Build-KnowledgeIndex.ps1'
$search = Join-Path $Root 'tools/Search-Knowledge.ps1'
$getArticles = Join-Path $Root 'tools/Get-KnowledgeArticles.ps1'
$utf8 = [Text.UTF8Encoding]::new($false, $true)

function Assert-True {
    param([bool] $Condition, [string] $Message)
    if (-not $Condition) {
        throw "Assertion failed: $Message"
    }
}

function Assert-Equal {
    param($Actual, $Expected, [string] $Message)
    if ($Actual -cne $Expected) {
        throw "Assertion failed: $Message. Expected '$Expected', got '$Actual'."
    }
}

function Assert-Sequence {
    param($Actual, $Expected, [string] $Message)
    $actualJson = ConvertTo-Json -InputObject @($Actual) -Compress
    $expectedJson = ConvertTo-Json -InputObject @($Expected) -Compress
    if ($actualJson -cne $expectedJson) {
        throw "Assertion failed: $Message. Expected $expectedJson, got $actualJson."
    }
}

function Assert-Throws {
    param([scriptblock] $Action, [string] $Pattern, [string] $Message)
    try {
        & $Action
    }
    catch {
        if ($_.Exception.Message -notmatch $Pattern) {
            throw "Assertion failed: $Message. Wrong error: $($_.Exception.Message)"
        }
        return
    }
    throw "Assertion failed: $Message. No error was thrown."
}

function Get-OutputByteCount {
    param([string] $Text)
    return [Text.Encoding]::UTF8.GetByteCount($Text) +
        [Text.Encoding]::UTF8.GetByteCount([Environment]::NewLine)
}

function Invoke-CatalogPages {
    param(
        [hashtable] $Arguments,
        [int] $MaxBytes = 4096
    )

    $allCandidates = [Collections.Generic.List[object]]::new()
    $allExcluded = [Collections.Generic.List[object]]::new()
    $offset = 0
    $snapshot = ''
    $shared = ''
    $pageCount = 0
    $lastPage = $null
    do {
        $pageArguments = @{} + $Arguments
        $pageArguments.MaxBytes = $MaxBytes
        $pageArguments.Offset = $offset
        if ($snapshot) {
            $pageArguments.Snapshot = $snapshot
        }
        $raw = & $search @pageArguments
        Assert-True ($raw -is [string]) 'catalog helper emitted exactly one JSON string'
        Assert-True ((Get-OutputByteCount -Text $raw) -le $MaxBytes) 'catalog page includes its newline in MaxBytes'
        $page = $raw | ConvertFrom-Json
        $pageCount++
        Assert-True ($pageCount -le 1000) 'catalog continuation terminates'
        Assert-Equal $page.offset $offset 'catalog offset is exact'
        Assert-Equal $page.returnedCount (@($page.candidates).Count + @($page.excludedByConfiguration).Count) 'page returnedCount matches rows'
        Assert-Equal $page.remainingCount ($page.totalCount - $offset - $page.returnedCount) 'page remainingCount is exact'

        $currentShared = [ordered]@{
            version = $page.version
            domain = $page.domain
            context = $page.context
            enabledLayers = $page.enabledLayers
            indexedLayers = $page.indexedLayers
            excludeConditional = $page.excludeConditional
            defaults = $page.defaults
            candidateCount = $page.candidateCount
            excludedByConfigurationCount = $page.excludedByConfigurationCount
            snapshot = $page.snapshot
            totalCount = $page.totalCount
        } | ConvertTo-Json -Depth 8 -Compress
        if (-not $shared) {
            $shared = $currentShared
            $snapshot = $page.snapshot
        }
        else {
            Assert-Equal $currentShared $shared 'catalog pages repeat shared context, defaults, totals, and snapshot'
        }

        foreach ($row in @($page.candidates)) {
            $allCandidates.Add($row)
        }
        foreach ($row in @($page.excludedByConfiguration)) {
            $allExcluded.Add($row)
        }
        if (-not $page.complete) {
            Assert-True ($null -ne $page.continuation) 'incomplete page has continuation'
            Assert-Equal $page.continuation.snapshot $snapshot 'continuation is snapshot-bound'
            Assert-True ($page.continuation.offset -gt $offset) 'continuation makes progress'
            $offset = $page.continuation.offset
        }
        $lastPage = $page
    } while (-not $page.complete)

    Assert-True ($null -eq $lastPage.continuation) 'final page has no continuation'
    Assert-Equal $allCandidates.Count $lastPage.candidateCount 'candidate total survives paging'
    Assert-Equal $allExcluded.Count $lastPage.excludedByConfigurationCount 'excluded total survives paging'
    return [pscustomobject]@{
        candidates = @($allCandidates)
        excluded = @($allExcluded)
        pages = $pageCount
        snapshot = $snapshot
        lastPage = $lastPage
    }
}

function Test-BodyRoundTrip {
    param(
        [string[]] $Paths,
        [string] $IndexPath,
        [switch] $Samples
    )

    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    for ($start = 0; $start -lt $Paths.Count; $start += 8) {
        $end = [Math]::Min($start + 7, $Paths.Count - 1)
        $remaining = @($Paths[$start..$end])
        $snapshot = ''
        do {
            $arguments = @{
                BCQualityRoot = $Root
                IndexPath = $IndexPath
                Paths = $remaining
                MaxArticles = 8
                MaxBytes = 16000
            }
            if ($Samples) {
                $arguments.Samples = $true
            }
            if ($snapshot) {
                $arguments.Snapshot = $snapshot
            }
            $raw = & $getArticles @arguments
            Assert-True ($raw -is [string]) 'article helper emitted exactly one JSON string'
            Assert-True ((Get-OutputByteCount -Text $raw) -le 16000) 'article batch includes its newline in MaxBytes'
            $batch = $raw | ConvertFrom-Json
            Assert-True ($batch.returnedCount -gt 0) 'article batching makes progress'
            Assert-Equal $batch.returnedCount @($batch.articles).Count 'article returnedCount matches rows'
            Assert-Equal $batch.complete (@($batch.remainingPaths).Count -eq 0) 'article completion matches remaining paths'
            if ($batch.complete) {
                Assert-True ($null -eq $batch.continuation) 'complete article batch has no continuation'
            }
            else {
                Assert-True ($batch.continuation.snapshot -match '^[a-f0-9]{64}$') 'article continuation is snapshot-bound'
            }

            foreach ($article in @($batch.articles)) {
                Assert-True ($seen.Add($article.path)) "body returned once: $($article.path)"
                $fullPath = Join-Path $Root ($article.path.Replace('/', [IO.Path]::DirectorySeparatorChar))
                $bytes = [IO.File]::ReadAllBytes($fullPath)
                $text = $utf8.GetString($bytes)
                $hash = [Convert]::ToHexString(
                    [Security.Cryptography.SHA256]::HashData($bytes)
                ).ToLowerInvariant()
                Assert-Equal $article.bytes $bytes.Length "byte count round-trips: $($article.path)"
                Assert-Equal $article.sha256 $hash "SHA-256 round-trips: $($article.path)"
                Assert-Equal $article.body $text "body round-trips: $($article.path)"
            }
            $remaining = @($batch.remainingPaths)
            $snapshot = if ($batch.complete) { '' } else { $batch.continuation.snapshot }
        } while ($remaining.Count)
    }
    Assert-Equal $seen.Count $Paths.Count 'every requested body round-trips without loss'
}

function New-NeutralArticle {
    param(
        [string] $FixtureRoot,
        [string] $Layer,
        [string] $Slug,
        [string] $Version = 'all',
        [string] $Technology = 'al',
        [string] $Country = 'w1',
        [string] $Area = 'all',
        [string] $Title = 'Neutral retrieval example',
        [string] $Description = 'Neutral retrieval metadata for deterministic tests.'
    )

    $directory = Join-Path $FixtureRoot "$Layer\knowledge\neutral"
    New-Item -ItemType Directory -Force -Path $directory | Out-Null
    $content = @"
---
bc-version: [$Version]
domain: neutral
keywords: [neutral, retrieval, deterministic]
technologies: [$Technology]
countries: [$Country]
application-area: [$Area]
---

# $Title

## Description

$Description
"@
    Set-Content -LiteralPath (Join-Path $directory "$Slug.md") -Value $content -Encoding utf8NoBOM
}

function Test-InvalidSourceIndexing {
    param(
        [string] $FixtureRoot,
        [string] $Field,
        [string] $ValidValue,
        [string] $InvalidValue
    )

    New-NeutralArticle -FixtureRoot $FixtureRoot -Layer microsoft -Slug valid-source
    New-NeutralArticle -FixtureRoot $FixtureRoot -Layer community -Slug invalid-source
    $articlePath = Join-Path $FixtureRoot 'community\knowledge\neutral\invalid-source.md'
    $text = [IO.File]::ReadAllText($articlePath, $utf8)
    $text = $text.Replace("$Field`: $ValidValue", "$Field`: $InvalidValue")
    [IO.File]::WriteAllText($articlePath, $text, $utf8)

    $indexPath = Join-Path (Split-Path $FixtureRoot -Parent) ("$Field-index.json")
    $generation = @(& $generator -BCQualityRoot $FixtureRoot -IndexPath $indexPath 3>&1)
    $warnings = @($generation | Where-Object { $_ -is [Management.Automation.WarningRecord] })
    Assert-Equal $warnings.Count 1 "scalar $Field source emits one omission warning"
    Assert-True (
        $warnings[0].Message -match
            "Skipping invalid knowledge article 'community/knowledge/neutral/invalid-source\.md': frontmatter field '$([regex]::Escape($Field))' must use non-empty bracket-array syntax\."
    ) "scalar $Field warning identifies the exact path and reason"
    $prepared = Get-Content -LiteralPath $indexPath -Raw -Encoding utf8 | ConvertFrom-Json
    Assert-Equal $prepared.articleCount 1 "scalar $Field source is omitted while its valid sibling is indexed"
    Assert-Sequence $prepared.articles.path @('microsoft/knowledge/neutral/valid-source.md') "scalar $Field index contains only the valid sibling"
    $catalog = & $search -BCQualityRoot $FixtureRoot -IndexPath $indexPath -Domain neutral |
        ConvertFrom-Json
    Assert-Sequence $catalog.candidates.path @('microsoft/knowledge/neutral/valid-source.md') "scalar $Field catalog retrieves the valid sibling"
    $valid = & $getArticles -BCQualityRoot $FixtureRoot -IndexPath $indexPath `
        -Paths 'microsoft/knowledge/neutral/valid-source.md' |
        ConvertFrom-Json
    Assert-True $valid.complete "scalar $Field valid sibling body retrieves completely"
    Assert-Throws {
        & $getArticles -BCQualityRoot $FixtureRoot -IndexPath $indexPath `
            -Paths 'community/knowledge/neutral/invalid-source.md'
    } 'Selected article is absent from the prepared index' "scalar $Field omitted source cannot be retrieved"
}

function Test-InvalidSemanticIndexing {
    param(
        [string] $FixtureRoot,
        [string] $CaseName,
        [string] $Field,
        [string] $ValidValue,
        [string] $InvalidValue,
        [string] $ExpectedReason
    )

    New-NeutralArticle -FixtureRoot $FixtureRoot -Layer microsoft -Slug valid-source
    New-NeutralArticle -FixtureRoot $FixtureRoot -Layer community -Slug invalid-source
    $articlePath = Join-Path $FixtureRoot 'community\knowledge\neutral\invalid-source.md'
    $text = [IO.File]::ReadAllText($articlePath, $utf8)
    $text = $text.Replace("$Field`: $ValidValue", "$Field`: $InvalidValue")
    [IO.File]::WriteAllText($articlePath, $text, $utf8)

    $indexPath = Join-Path (Split-Path $FixtureRoot -Parent) ("$CaseName-index.json")
    $generation = @(& $generator -BCQualityRoot $FixtureRoot -IndexPath $indexPath 3>&1)
    $warnings = @($generation | Where-Object { $_ -is [Management.Automation.WarningRecord] })
    Assert-Equal $warnings.Count 1 "$CaseName emits one omission warning"
    Assert-Equal $warnings[0].Message "Skipping invalid knowledge article 'community/knowledge/neutral/invalid-source.md': $ExpectedReason." "$CaseName warning identifies exact path and reason"

    $prepared = Get-Content -LiteralPath $indexPath -Raw -Encoding utf8 | ConvertFrom-Json
    Assert-Equal $prepared.articleCount 1 "$CaseName omits invalid source and retains valid sibling"
    Assert-Sequence $prepared.articles.path @('microsoft/knowledge/neutral/valid-source.md') "$CaseName index contains only valid sibling"
    Assert-True ($prepared.sourceSnapshot -match '^[a-f0-9]{64}$') "$CaseName source snapshot remains valid"
    $validRow = $prepared.articles[0]
    $manifest = @(
        [ordered]@{ path = $validRow.path; sha256 = $validRow.sourceSha256 }
    )
    $manifestBytes = [Text.Encoding]::UTF8.GetBytes(
        (ConvertTo-Json -InputObject $manifest -Depth 8 -Compress)
    )
    $expectedSnapshot = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData($manifestBytes)
    ).ToLowerInvariant()
    Assert-Equal $prepared.sourceSnapshot $expectedSnapshot "$CaseName source snapshot covers only retained rows"

    $catalog = & $search -BCQualityRoot $FixtureRoot -IndexPath $indexPath -Domain neutral |
        ConvertFrom-Json
    Assert-Sequence $catalog.candidates.path @('microsoft/knowledge/neutral/valid-source.md') "$CaseName catalog retains valid sibling"
    $valid = & $getArticles -BCQualityRoot $FixtureRoot -IndexPath $indexPath `
        -Paths 'microsoft/knowledge/neutral/valid-source.md' |
        ConvertFrom-Json
    Assert-True $valid.complete "$CaseName valid sibling body retrieves"
    Assert-Throws {
        & $getArticles -BCQualityRoot $FixtureRoot -IndexPath $indexPath `
            -Paths 'community/knowledge/neutral/invalid-source.md'
    } 'Selected article is absent from the prepared index' "$CaseName invalid source cannot be retrieved"
}

function Test-InvalidEnabledLayers {
    param(
        [string] $FixtureRoot,
        [string] $CaseName,
        $Layers,
        [string] $ExpectedPattern
    )

    $indexPath = Join-Path (Split-Path $FixtureRoot -Parent) ("layers-$CaseName.json")
    $arguments = @{
        BCQualityRoot = $FixtureRoot
        IndexPath = $indexPath
        EnabledLayers = $Layers
    }
    Assert-Throws {
        & $generator @arguments
    } $ExpectedPattern "$CaseName EnabledLayers fails"
    Assert-True (-not (Test-Path -LiteralPath $indexPath)) "$CaseName fails before index creation"
}

function Test-DiscoveryTrace {
    param(
        [string] $IndexPath,
        [string] $TraceDirectory
    )

    $schemaPath = Join-Path $Root 'schemas/discovery-trace.schema.json'
    New-Item -ItemType Directory -Force -Path $TraceDirectory | Out-Null
    $tracePath = Join-Path $TraceDirectory 'trace.jsonl'
    $previous = $env:BCQUALITY_DISCOVERY_TRACE
    try {
        $catalogArguments = @{
            BCQualityRoot = $Root
            IndexPath = $IndexPath
            Domain = 'performance'
            Technologies = @('al')
            MaxBytes = 4096
        }
        $env:BCQUALITY_DISCOVERY_TRACE = $null
        $untracedPages = [Collections.Generic.List[string]]::new()
        $offset = 0
        $snapshot = ''
        do {
            $arguments = $catalogArguments + @{ Offset = $offset }
            if ($snapshot) { $arguments.Snapshot = $snapshot }
            $raw = & $search @arguments
            $untracedPages.Add($raw)
            $page = $raw | ConvertFrom-Json
            if (-not $page.complete) {
                $offset = $page.continuation.offset
                $snapshot = $page.continuation.snapshot
            }
        } while (-not $page.complete)
        Assert-True ($untracedPages.Count -gt 1) 'trace test pages the catalog'
        Assert-True (-not (Test-Path -LiteralPath $tracePath)) 'tracing is off by default'

        $articlePaths = @(
            $untracedPages[0] | ConvertFrom-Json | ForEach-Object candidates |
                Select-Object -First 8 | ForEach-Object path
        )
        $untracedArticles = & $getArticles -BCQualityRoot $Root -IndexPath $IndexPath `
            -Paths $articlePaths
        $sample = @(
            Get-ChildItem -LiteralPath (Join-Path $Root 'microsoft/knowledge/performance') -File -Filter '*.good.al' |
                Sort-Object Name |
                ForEach-Object { "microsoft/knowledge/performance/$($_.Name)" } |
                Where-Object {
                    try {
                        $null = & $getArticles -BCQualityRoot $Root -IndexPath $IndexPath -Paths @($_) -Samples
                        $true
                    }
                    catch { $false }
                } |
                Select-Object -First 1
        )
        Assert-Equal $sample.Count 1 'trace test finds one linked sample'
        $untracedSample = & $getArticles -BCQualityRoot $Root -IndexPath $IndexPath -Paths $sample -Samples
        Assert-True (-not (Test-Path -LiteralPath $tracePath)) 'untraced body retrieval writes no trace'

        $env:BCQUALITY_DISCOVERY_TRACE = $tracePath
        $offset = 0
        $snapshot = ''
        for ($i = 0; $i -lt $untracedPages.Count; $i++) {
            $arguments = $catalogArguments + @{ Offset = $offset }
            if ($snapshot) { $arguments.Snapshot = $snapshot }
            $raw = & $search @arguments
            Assert-Equal $raw $untracedPages[$i] "traced catalog page $i is byte-identical"
            $page = $raw | ConvertFrom-Json
            if (-not $page.complete) {
                $offset = $page.continuation.offset
                $snapshot = $page.continuation.snapshot
            }
        }
        $tracedArticles = & $getArticles -BCQualityRoot $Root -IndexPath $IndexPath `
            -Paths $articlePaths
        Assert-Equal $tracedArticles $untracedArticles 'traced article batch is byte-identical'
        $tracedSample = & $getArticles -BCQualityRoot $Root -IndexPath $IndexPath -Paths $sample -Samples
        Assert-Equal $tracedSample $untracedSample 'traced sample batch is byte-identical'

        $lines = @([IO.File]::ReadAllText($tracePath, $utf8).Split("`n") | Where-Object { $_ })
        Assert-Equal $lines.Count ($untracedPages.Count + 2) 'one trace record per successful call'
        if ((Get-Command Test-Json).Parameters.ContainsKey('SchemaFile')) {
            foreach ($line in $lines) {
                Assert-True ($line | Test-Json -SchemaFile $schemaPath) 'trace record satisfies its schema'
            }
        }
        $records = @($lines | ForEach-Object { $_ | ConvertFrom-Json })
        for ($i = 0; $i -lt $untracedPages.Count; $i++) {
            $page = $untracedPages[$i] | ConvertFrom-Json
            $record = $records[$i]
            Assert-Equal $record.tool 'catalog' "catalog record $i names its tool"
            Assert-Equal $record.snapshot $page.snapshot "catalog record $i carries the page snapshot"
            Assert-Equal $record.offset $page.offset "catalog record $i carries the page offset"
            Assert-Equal $record.complete $page.complete "catalog record $i carries completion"
            Assert-Sequence @($record.candidates.path) @($page.candidates.path) "catalog record $i lists returned rows"
            Assert-Sequence @($record.candidates.applicability) @($page.candidates.applicability) "catalog record $i keeps applicability"
            Assert-Equal $record.bytes (Get-OutputByteCount -Text $untracedPages[$i]) "catalog record $i counts page bytes"
        }
        $batch = $untracedArticles | ConvertFrom-Json
        $record = $records[$untracedPages.Count]
        Assert-Equal $record.tool 'articles' 'article record names its tool'
        Assert-Equal $record.kind 'articles' 'article record names its kind'
        Assert-Sequence @($record.requested) $articlePaths 'article record lists requested paths'
        Assert-Sequence @($record.delivered.path) @($batch.articles.path) 'article record lists delivered paths'
        Assert-Sequence @($record.delivered.sha256) @($batch.articles.sha256) 'article record keeps delivered hashes'
        Assert-Sequence @($record.remaining) @($batch.remainingPaths) 'article record lists remaining paths'
        Assert-Equal $record.complete $batch.complete 'article record carries completion'
        Assert-True (-not $batch.complete) 'trace test covers an incomplete body batch'
        Assert-True (-not ($lines[$untracedPages.Count] -match '"body"')) 'article record never contains bodies'
        $sampleRecord = $records[-1]
        Assert-Equal $sampleRecord.kind 'samples' 'sample record names its kind'
        Assert-Sequence @($sampleRecord.delivered.path) $sample 'sample record lists delivered sample'

        $before = [IO.File]::ReadAllBytes($tracePath)
        $null = & $getArticles -BCQualityRoot $Root -IndexPath $IndexPath -Paths $articlePaths
        $after = [IO.File]::ReadAllBytes($tracePath)
        Assert-Equal ([Text.Encoding]::UTF8.GetString($after, $before.Length, $after.Length - $before.Length)) `
            ($lines[$untracedPages.Count] + "`n") 'trace records are deterministic'

        $lineCount = $lines.Count + 1
        Assert-Throws {
            & $getArticles -BCQualityRoot $Root -IndexPath $IndexPath -Paths @('microsoft/knowledge/performance/does-not-exist.md')
        } 'Knowledge path does not exist' 'failed retrieval still fails'
        $afterFailure = @([IO.File]::ReadAllText($tracePath, $utf8).Split("`n") | Where-Object { $_ })
        Assert-Equal $afterFailure.Count ($lineCount + 1) 'a failed call appends one failed record'
        $failedRecord = $afterFailure[-1] | ConvertFrom-Json
        Assert-True ($failedRecord.failed -and $failedRecord.tool -ceq 'articles') 'failed record names the failing helper'
        Assert-Sequence @($failedRecord.requested) @('microsoft/knowledge/performance/does-not-exist.md') 'failed record keeps the requested path'
        if ((Get-Command Test-Json).Parameters.ContainsKey('SchemaFile')) {
            Assert-True ($afterFailure[-1] | Test-Json -SchemaFile $schemaPath) 'failed record satisfies its schema'
        }
        Assert-Equal $failedRecord.errorCategory 'invalid-path' 'failed record carries a stable error category'

        # Synthetic absolute paths with spaces: no component may survive in the trace.
        $spacedDirectory = Join-Path $TraceDirectory 'Qx7 Synthetic User\Qx7 Private Folder'
        $localPath = Join-Path $spacedDirectory 'qx7 secret notes.md'
        Assert-Throws {
            & $getArticles -BCQualityRoot $Root -IndexPath $IndexPath -Paths @($localPath)
        } 'Invalid knowledge path' 'absolute path request fails'
        $absoluteLine = @([IO.File]::ReadAllText($tracePath, $utf8).Split("`n") | Where-Object { $_ })[-1]
        $absoluteRecord = $absoluteLine | ConvertFrom-Json
        Assert-Equal @($absoluteRecord.requested).Count 0 'failed record drops a non-relative requested path'
        Assert-Equal $absoluteRecord.invalidRequested 1 'failed record counts the dropped path'
        Assert-Equal $absoluteRecord.errorCategory 'invalid-path' 'absolute path failure is categorized'
        Assert-True (-not ($absoluteRecord.PSObject.Properties.Name -contains 'error')) 'failed record stores no exception text'
        $missingIndex = Join-Path $spacedDirectory 'qx7 missing index.json'
        Assert-Throws {
            & $search -BCQualityRoot $Root -IndexPath $missingIndex -Domain 'Qx7 Bad Domain' -Technologies @('al')
        } 'Knowledge index' 'missing index fails'
        $catalogLine = @([IO.File]::ReadAllText($tracePath, $utf8).Split("`n") | Where-Object { $_ })[-1]
        $catalogFailure = $catalogLine | ConvertFrom-Json
        Assert-True ($catalogFailure.invalidDomain -and -not ($catalogFailure.PSObject.Properties.Name -contains 'domain')) 'failed record drops a malformed domain'
        Assert-Equal $catalogFailure.errorCategory 'index-unavailable' 'missing index is categorized'
        $traceRoot = Split-Path $TraceDirectory -Leaf
        foreach ($line in @($absoluteLine, $catalogLine)) {
            Assert-True ($line -notmatch '(?i)qx7|synthetic|private|secret|notes|missing index') "failed record keeps no component of a spaced absolute path: $line"
            Assert-True (-not $line.Contains($traceRoot)) 'failed record keeps no local directory name'
        }
        if ((Get-Command Test-Json).Parameters.ContainsKey('SchemaFile')) {
            Assert-True ($absoluteLine | Test-Json -SchemaFile $schemaPath) 'article failure satisfies its schema'
            Assert-True ($catalogLine | Test-Json -SchemaFile $schemaPath) 'catalog failure satisfies its schema'
            $withText = ($absoluteRecord | ConvertTo-Json -Compress -Depth 5).TrimEnd('}') + ',"error":"text"}'
            Assert-True (-not ($withText | Test-Json -SchemaFile $schemaPath -ErrorAction SilentlyContinue)) 'schema rejects exception text in failed records'
        }

        $env:BCQUALITY_DISCOVERY_TRACE = $null
        $untracedDomains = & $search -BCQualityRoot $Root -IndexPath $IndexPath -ListDomains -Technologies @('al')
        $env:BCQUALITY_DISCOVERY_TRACE = $tracePath
        $tracedDomains = & $search -BCQualityRoot $Root -IndexPath $IndexPath -ListDomains -Technologies @('al')
        Assert-Equal $tracedDomains $untracedDomains 'traced domain directory is byte-identical'
        $directory = $tracedDomains | ConvertFrom-Json
        $indexDomains = @((Get-Content -LiteralPath $IndexPath -Raw | ConvertFrom-Json).articles.domain | Sort-Object -Unique -CaseSensitive)
        Assert-True $directory.complete 'domain directory fits one page'
        Assert-Sequence @($directory.domains.domain) $indexDomains 'domain directory lists every indexed domain alphabetically'
        Assert-True (@($directory.domains | Where-Object { $_.applicable + $_.conditional -lt 1 }).Count -eq 0) 'every listed domain has rows'
        $domainRecord = @([IO.File]::ReadAllText($tracePath, $utf8).Split("`n") | Where-Object { $_ })[-1] | ConvertFrom-Json
        Assert-Equal $domainRecord.tool 'domains' 'domain directory call is traced'
        Assert-Sequence @($domainRecord.domains) $indexDomains 'domain record lists returned domains'

        $warnings = $null
        $unknown = & $search -BCQualityRoot $Root -IndexPath $IndexPath -Domain 'no-such-domain' -WarningVariable warnings -WarningAction SilentlyContinue
        Assert-Equal (@(($unknown | ConvertFrom-Json).candidates).Count) 0 'unknown domain keeps the empty page'
        Assert-True ([string]$warnings -like '*-ListDomains*') 'unknown domain warns with the recovery'
        $unknownRecord = @([IO.File]::ReadAllText($tracePath, $utf8).Split("`n") | Where-Object { $_ })[-1] | ConvertFrom-Json
        Assert-True (-not $unknownRecord.domainKnown) 'unknown domain is traced as domainKnown=false'
        Assert-True $records[0].domainKnown 'known domain is traced as domainKnown=true'

        foreach ($invalid in @('relative\trace.jsonl', (Join-Path $TraceDirectory 'trace.json'), (Join-Path $TraceDirectory 'missing\trace.jsonl'))) {
            $env:BCQUALITY_DISCOVERY_TRACE = $invalid
            Assert-Throws { & $search @catalogArguments } 'BCQUALITY_DISCOVERY_TRACE' "invalid trace path fails explicitly: $invalid"
            Assert-Throws { & $getArticles -BCQualityRoot $Root -IndexPath $IndexPath -Paths $articlePaths } 'BCQUALITY_DISCOVERY_TRACE' "invalid trace path fails body retrieval: $invalid"
        }

        # A fresh process has no caller variable to fall back on, so the helper's
        # own error handler must not mask the configuration error.
        $freshDirectory = Join-Path $TraceDirectory 'fresh'
        New-Item -ItemType Directory -Force -Path $freshDirectory | Out-Null
        $otherTrace = Join-Path $freshDirectory 'other.jsonl'
        [IO.File]::WriteAllText($otherTrace, "{`"existing`":true}`n")
        $otherBefore = [IO.File]::ReadAllBytes($otherTrace)
        $env:BCQUALITY_DISCOVERY_TRACE = 'other.jsonl'
        foreach ($command in @(
            "& '$search' -BCQualityRoot '$Root' -IndexPath '$IndexPath' -Domain performance -Technologies al",
            "& '$getArticles' -BCQualityRoot '$Root' -IndexPath '$IndexPath' -Paths '$($articlePaths[0])'"
        )) {
            Push-Location $freshDirectory
            try {
                $output = (& pwsh -NoProfile -NonInteractive -Command $command 2>&1 | Out-String)
                $exitCode = $LASTEXITCODE
            }
            finally {
                Pop-Location
            }
            Assert-True ($exitCode -ne 0) "fresh-process helper fails on an invalid trace setting: $command"
            Assert-True ($output -match 'BCQUALITY_DISCOVERY_TRACE must be an absolute') "fresh-process helper reports the configuration error: $output"
            Assert-True ($output -notmatch 'cannot be retrieved because it has not been set') 'configuration error is not masked by the error handler'
        }
        Assert-Sequence ([IO.File]::ReadAllBytes($otherTrace)) $otherBefore 'invalid trace setting leaves other trace files untouched'
        Assert-Equal @(Get-ChildItem -LiteralPath $freshDirectory -File).Count 1 'invalid trace setting creates no file'
        Write-Host "Discovery trace check passed: $($lines.Count) records, byte-identical output."
    }
    finally {
        $env:BCQUALITY_DISCOVERY_TRACE = $previous
    }
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("bcquality_retrieval_" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
try {
    $indexPath = Join-Path $tmp 'knowledge-index.json'
    & $generator -BCQualityRoot $Root -IndexPath $indexPath | Out-Null
    $index = Get-Content -LiteralPath $indexPath -Raw -Encoding utf8 | ConvertFrom-Json

    # Check the declared finder route and real tool reachability, not model compliance.
    $errorSkill = Get-Content -LiteralPath (Join-Path $Root 'microsoft/skills/review/al-error-handling-review.md') -Raw
    $errorSource = [regex]::Match($errorSkill, '(?ms)^## Source\r?\n(.*?)(?=^## )').Groups[1].Value
    $sourceDomains = @([regex]::Matches($errorSource, '-Domain ([a-z-]+)') | ForEach-Object { $_.Groups[1].Value })
    Assert-Sequence $sourceDomains @('error-handling', 'web-services') 'error-handling declares its own and supplementary HTTP catalogs'
    foreach ($cue in @('HttpClient.Get', 'HttpClient.Post', 'resolved call paths', 'same known task dimensions and enabled layers')) {
        Assert-True ($errorSource.Contains($cue)) "supplementary source retains '$cue'"
    }
    $httpArticleNames = @(
        [regex]::Matches($errorSource, '\]\(\.\./\.\./knowledge/web-services/([a-z-]+\.md)\)') |
            ForEach-Object { $_.Groups[1].Value }
    )
    Assert-Sequence $httpArticleNames @(
        'handle-httpclient-platform-failure-before-response-access.md'
        'check-http-status-before-consuming-response-body.md'
    ) 'supplementary source names only the two canonical HTTP articles'
    $httpArguments = @{
        BCQualityRoot = $Root
        IndexPath = $indexPath
        EnabledLayers = @('microsoft', 'community', 'custom')
        Technologies = @('al')
        BCVersion = 28
        Countries = @('w1')
    }
    $ownCatalog = Invoke-CatalogPages -Arguments ($httpArguments + @{ Domain = $sourceDomains[0] })
    Assert-True (-not @($ownCatalog.candidates | Where-Object { $_.path -like '*/knowledge/web-services/*' }).Count) 'the primary catalog does not silently expand domains'
    $httpCatalog = Invoke-CatalogPages -Arguments ($httpArguments + @{ Domain = $sourceDomains[1] })
    $httpRows = @($httpCatalog.candidates | Where-Object { $httpArticleNames -ccontains ($_.path -split '/')[-1] })
    $expectedHttpPaths = @(
        $index.articles |
            Where-Object { $_.domain -ceq 'web-services' -and $httpArticleNames -ccontains ($_.path -split '/')[-1] } |
            ForEach-Object path |
            Sort-Object
    )
    foreach ($name in $httpArticleNames) {
        Assert-True ($expectedHttpPaths -ccontains "microsoft/knowledge/web-services/$name") "canonical owner exists for $name"
    }
    Assert-Sequence @($httpRows.path | Sort-Object) $expectedHttpPaths 'supplementary selection preserves exact paths across layers'
    Test-BodyRoundTrip -Paths $httpRows.path -IndexPath $indexPath
    foreach ($excludedContext in @(
        @{ EnabledLayers = @() }
        @{ Technologies = @('javascript') }
    )) {
        $arguments = $httpArguments + @{ Domain = $sourceDomains[1] }
        foreach ($key in $excludedContext.Keys) {
            $arguments[$key] = $excludedContext[$key]
        }
        $catalog = Invoke-CatalogPages -Arguments $arguments
        $selected = @($catalog.candidates | Where-Object { $httpArticleNames -ccontains ($_.path -split '/')[-1] })
        Assert-Equal $selected.Count 0 'supplementary selection respects disabled layers and nonmatching technology'
    }
    Write-Host 'HTTP source contract and exact-body reachability passed; model routing was not evaluated.'

    $diskArticlePaths = @(
        foreach ($layer in 'microsoft', 'community', 'custom') {
            $knowledge = Join-Path $Root "$layer\knowledge"
            if (Test-Path -LiteralPath $knowledge) {
                Get-ChildItem -LiteralPath $knowledge -Recurse -File -Filter '*.md' |
                    ForEach-Object {
                        [IO.Path]::GetRelativePath($Root, $_.FullName).Replace('\', '/')
                    }
            }
        }
    ) | Sort-Object
    Assert-Equal $index.articleCount $diskArticlePaths.Count 'index covers every current article'
    Assert-True ($index.sourceSnapshot -match '^[a-f0-9]{64}$') 'index carries an exact source snapshot'

    $allCatalogRows = [Collections.Generic.List[object]]::new()
    $domains = @($index.articles.domain | Sort-Object -Unique)
    foreach ($domain in $domains) {
        $catalog = Invoke-CatalogPages -Arguments @{
            BCQualityRoot = $Root
            IndexPath = $indexPath
            Domain = $domain
        }
        Assert-Equal $catalog.excluded.Count 0 "all layers enabled for $domain"
        foreach ($row in $catalog.candidates) {
            $allCatalogRows.Add($row)
        }
    }

    $expectedRows = @($index.articles | Sort-Object path)
    $actualRows = @($allCatalogRows | Sort-Object path)
    Assert-Equal $actualRows.Count $expectedRows.Count 'paged union has no top-k or query-based loss'
    Assert-Sequence ($actualRows.path) ($expectedRows.path) 'paged union equals all READ-filtered candidates'
    Assert-Equal @($actualRows.path | Sort-Object -Unique).Count $actualRows.Count 'catalog does not deduplicate distinct paths'

    $defaults = [ordered]@{
        'bc-version' = @('all')
        technologies = @('al')
        countries = @('w1')
        'application-area' = @('all')
    }
    for ($i = 0; $i -lt $actualRows.Count; $i++) {
        $actual = $actualRows[$i]
        $expected = $expectedRows[$i]
        Assert-Equal $actual.path $expected.path 'catalog preserves exact path'
        Assert-Equal $actual.layer $expected.layer 'catalog preserves layer'
        Assert-Sequence $actual.keywords $expected.keywords 'catalog preserves full keywords'
        Assert-Equal $actual.title $expected.title 'catalog preserves title'
        Assert-Equal $actual.description $expected.description 'catalog preserves one-line description'

        $unknown = [Collections.Generic.List[string]]::new()
        foreach ($field in $defaults.Keys) {
            $expectedValues = @($expected.$field)
            $sentinel = switch ($field) {
                'bc-version' { 'all' }
                'countries' { 'w1' }
                'application-area' { 'all' }
                default { '' }
            }
            if (-not $sentinel -or $expectedValues -notcontains $sentinel) {
                $unknown.Add($field)
            }
            $hasField = $actual.PSObject.Properties.Name -ccontains $field
            if (($expectedValues -join "`0") -ceq (@($defaults[$field]) -join "`0")) {
                Assert-True (-not $hasField) "default field is inherited from page: $field"
            }
            else {
                Assert-True $hasField "non-default field survives paging: $field"
                Assert-Sequence $actual.$field $expectedValues "non-default field is exact: $field"
            }
        }
        Assert-Equal $actual.applicability ($(if ($unknown.Count) { 'conditional' } else { 'applicable' })) 'applicability verdict is explicit'
        Assert-Sequence $actual.unknownDimensions @($unknown) 'unknown dimensions are explicit'
    }

    $performanceFirst = & $search -BCQualityRoot $Root -IndexPath $indexPath -Domain performance -MaxBytes 4096 |
        ConvertFrom-Json
    Assert-True (-not $performanceFirst.complete) 'large domain produces deterministic continuation'
    Assert-Throws {
        & $search -BCQualityRoot $Root -IndexPath $indexPath -Domain performance -MaxBytes 4096 -Offset $performanceFirst.continuation.offset
    } 'Continuation requires Snapshot' 'continuation without snapshot fails'
    Assert-Throws {
        & $search -BCQualityRoot $Root -IndexPath $indexPath -Domain performance -Offset $performanceFirst.totalCount
    } 'Invalid Offset' 'offset at total fails'
    Assert-Throws {
        & $search -BCQualityRoot $Root -IndexPath $indexPath -Domain performance -Offset 1 -Snapshot ('0' * 64)
    } 'Snapshot changed' 'wrong snapshot fails'

    $changedRawIndex = Join-Path $tmp 'changed-raw-index.json'
    $changedRaw = Get-Content -LiteralPath $indexPath -Raw -Encoding utf8 | ConvertFrom-Json
    $changedRaw.generatedAt = [DateTimeOffset]::UtcNow.ToString('O')
    $changedRaw | ConvertTo-Json -Depth 8 -Compress |
        Set-Content -LiteralPath $changedRawIndex -Encoding utf8NoBOM -NoNewline
    Assert-Throws {
        & $search -BCQualityRoot $Root -IndexPath $changedRawIndex -Domain performance `
            -MaxBytes 4096 -Offset $performanceFirst.continuation.offset `
            -Snapshot $performanceFirst.continuation.snapshot
    } 'Snapshot changed' 'continuation is bound to the exact prepared index bytes'

    $malformedIndex = Join-Path $tmp 'malformed.json'
    Set-Content -LiteralPath $malformedIndex -Value '{not-json' -Encoding utf8NoBOM
    Assert-Throws {
        & $search -BCQualityRoot $Root -IndexPath $malformedIndex -Domain performance
    } 'Malformed knowledge index JSON' 'malformed JSON fails'

    $unsafeIndex = Join-Path $tmp 'unsafe.json'
    $unsafe = Get-Content -LiteralPath $indexPath -Raw -Encoding utf8 | ConvertFrom-Json
    $unsafe.articles[0].path = '../outside.md'
    $unsafe | ConvertTo-Json -Depth 8 -Compress |
        Set-Content -LiteralPath $unsafeIndex -Encoding utf8NoBOM
    Assert-Throws {
        & $search -BCQualityRoot $Root -IndexPath $unsafeIndex -Domain performance
    } 'Invalid knowledge path' 'unsafe indexed path fails'

    $invalidRowIndex = Join-Path $tmp 'invalid-row.json'
    $invalidRow = Get-Content -LiteralPath $indexPath -Raw -Encoding utf8 | ConvertFrom-Json
    $invalidRow.articles[0].keywords = @()
    $invalidRow | ConvertTo-Json -Depth 8 -Compress |
        Set-Content -LiteralPath $invalidRowIndex -Encoding utf8NoBOM
    Assert-Throws {
        & $search -BCQualityRoot $Root -IndexPath $invalidRowIndex -Domain performance
    } 'Malformed knowledge index row' 'malformed index row fails'

    $semanticCorruptIndex = Join-Path $tmp 'semantic-corrupt-row.json'
    $semanticCorrupt = Get-Content -LiteralPath $indexPath -Raw -Encoding utf8 | ConvertFrom-Json
    $semanticCorrupt.articles[0].countries = @('usa')
    $semanticCorrupt | ConvertTo-Json -Depth 8 -Compress |
        Set-Content -LiteralPath $semanticCorruptIndex -Encoding utf8NoBOM
    Assert-Throws {
        & $search -BCQualityRoot $Root -IndexPath $semanticCorruptIndex -Domain performance
    } 'Malformed knowledge index row.*invalid countries' 'search rejects semantically invalid external index rows'

    $corruptSemanticCases = @(
        @{ name = 'uppercase-all'; field = 'bc-version'; value = @('ALL'); reason = 'invalid bc-version' },
        @{ name = 'uppercase-w1'; field = 'countries'; value = @('W1'); reason = 'invalid countries' },
        @{ name = 'zero-open-range'; field = 'bc-version'; value = @('"0.."'); reason = 'invalid bc-version range bound' },
        @{ name = 'zero-closed-range'; field = 'bc-version'; value = @('"0..0"'); reason = 'invalid bc-version range bound' }
    )
    foreach ($case in $corruptSemanticCases) {
        $corruptPath = Join-Path $tmp ("corrupt-$($case.name).json")
        $corrupt = Get-Content -LiteralPath $indexPath -Raw -Encoding utf8 | ConvertFrom-Json
        $corrupt.articles[0].PSObject.Properties[$case.field].Value = $case.value
        $corrupt | ConvertTo-Json -Depth 8 -Compress |
            Set-Content -LiteralPath $corruptPath -Encoding utf8NoBOM
        Assert-Throws {
            & $search -BCQualityRoot $Root -IndexPath $corruptPath -Domain performance
        } "Malformed knowledge index row.*$([regex]::Escape($case.reason))" "search rejects $($case.name) in an external index"
    }

    $invalidUtf8Root = Join-Path $tmp 'invalid-utf8-source'
    New-NeutralArticle -FixtureRoot $invalidUtf8Root -Layer microsoft -Slug valid-catalog
    New-NeutralArticle -FixtureRoot $invalidUtf8Root -Layer community -Slug invalid-utf8-source
    $invalidUtf8Article = Join-Path $invalidUtf8Root 'community\knowledge\neutral\invalid-utf8-source.md'
    $validBytes = [IO.File]::ReadAllBytes($invalidUtf8Article)
    [IO.File]::WriteAllBytes($invalidUtf8Article, [byte[]]@($validBytes + @(0xc3, 0x28)))
    $invalidUtf8Index = Join-Path $tmp 'invalid-utf8-index.json'
    $generation = @(& $generator -BCQualityRoot $invalidUtf8Root -IndexPath $invalidUtf8Index 3>&1)
    $warnings = @($generation | Where-Object { $_ -is [Management.Automation.WarningRecord] })
    Assert-Equal $warnings.Count 1 'malformed UTF-8 source emits one omission warning'
    Assert-Equal $warnings[0].Message "Skipping invalid knowledge article 'community/knowledge/neutral/invalid-utf8-source.md': invalid UTF-8." 'malformed UTF-8 warning identifies the exact path and reason'
    $invalidUtf8Prepared = Get-Content -LiteralPath $invalidUtf8Index -Raw -Encoding utf8 |
        ConvertFrom-Json
    Assert-Equal $invalidUtf8Prepared.articleCount 1 'malformed UTF-8 source is omitted while its valid sibling is indexed'
    Assert-Sequence $invalidUtf8Prepared.articles.path @('microsoft/knowledge/neutral/valid-catalog.md') 'malformed UTF-8 index contains only the valid sibling'
    $validCatalog = & $search -BCQualityRoot $invalidUtf8Root -IndexPath $invalidUtf8Index -Domain neutral |
        ConvertFrom-Json
    Assert-Sequence $validCatalog.candidates.path @('microsoft/knowledge/neutral/valid-catalog.md') 'catalog retrieves the valid sibling after malformed UTF-8 omission'
    $validBody = & $getArticles -BCQualityRoot $invalidUtf8Root -IndexPath $invalidUtf8Index `
        -Paths 'microsoft/knowledge/neutral/valid-catalog.md' |
        ConvertFrom-Json
    Assert-True $validBody.complete 'valid sibling body retrieves after malformed UTF-8 omission'
    Assert-Throws {
        & $getArticles -BCQualityRoot $invalidUtf8Root -IndexPath $invalidUtf8Index `
            -Paths 'community/knowledge/neutral/invalid-utf8-source.md'
    } 'Selected article is absent from the prepared index' 'omitted malformed UTF-8 source cannot be retrieved'

    $scalarCases = @(
        @{ field = 'bc-version'; valid = '[all]'; invalid = 'all' },
        @{ field = 'keywords'; valid = '[neutral, retrieval, deterministic]'; invalid = 'neutral' },
        @{ field = 'technologies'; valid = '[al]'; invalid = 'al' },
        @{ field = 'countries'; valid = '[w1]'; invalid = 'w1' },
        @{ field = 'application-area'; valid = '[all]'; invalid = 'all' }
    )
    foreach ($case in $scalarCases) {
        Test-InvalidSourceIndexing -FixtureRoot (Join-Path $tmp "scalar-$($case.field)") `
            -Field $case.field -ValidValue $case.valid -InvalidValue $case.invalid
    }

    $semanticCases = @(
        @{ name = 'mixed-version-sentinel'; field = 'bc-version'; valid = '[all]'; invalid = '[all, 27]'; reason = 'mixed bc-version sentinel' },
        @{ name = 'invalid-country'; field = 'countries'; valid = '[w1]'; invalid = '[usa]'; reason = 'invalid countries' },
        @{ name = 'descending-version-range'; field = 'bc-version'; valid = '[all]'; invalid = '["28..27"]'; reason = 'descending bc-version range' },
        @{ name = 'malformed-version-range'; field = 'bc-version'; valid = '[all]'; invalid = '[twenty-seven]'; reason = 'invalid bc-version' },
        @{ name = 'malformed-keyword'; field = 'keywords'; valid = '[neutral, retrieval, deterministic]'; invalid = '[neutral, Bad_Token, deterministic]'; reason = 'invalid keywords' },
        @{ name = 'malformed-technology'; field = 'technologies'; valid = '[al]'; invalid = '[AL]'; reason = 'invalid technologies' },
        @{ name = 'malformed-application-area'; field = 'application-area'; valid = '[all]'; invalid = '[finance_]'; reason = 'invalid application-area' },
        @{ name = 'uppercase-version-sentinel'; field = 'bc-version'; valid = '[all]'; invalid = '[ALL]'; reason = 'invalid bc-version' },
        @{ name = 'uppercase-country-sentinel'; field = 'countries'; valid = '[w1]'; invalid = '[W1]'; reason = 'invalid countries' },
        @{ name = 'zero-open-version-range'; field = 'bc-version'; valid = '[all]'; invalid = '["0.."]'; reason = 'invalid bc-version range bound' },
        @{ name = 'zero-closed-version-range'; field = 'bc-version'; valid = '[all]'; invalid = '["0..0"]'; reason = 'invalid bc-version range bound' }
    )
    foreach ($case in $semanticCases) {
        Test-InvalidSemanticIndexing -FixtureRoot (Join-Path $tmp "semantic-$($case.name)") `
            -CaseName $case.name -Field $case.field -ValidValue $case.valid `
            -InvalidValue $case.invalid -ExpectedReason $case.reason
    }

    Assert-Throws {
        & $search -BCQualityRoot $Root -IndexPath $indexPath -Domain ('x' * 2000) -MaxBytes 1024
    } 'Page envelope exceeds' 'oversized page envelope fails'

    $articlePaths = @($index.articles.path | Sort-Object)
    Assert-Sequence $articlePaths $diskArticlePaths 'exact article path union matches disk'
    Assert-Throws {
        & $getArticles -BCQualityRoot $Root -IndexPath $indexPath -Paths @($articlePaths[0..8])
    } 'exceeds MaxArticles=8' 'exact retrieval rejects path batches larger than eight'
    $samplePaths = @(
        foreach ($layer in 'microsoft', 'community', 'custom') {
            $knowledge = Join-Path $Root "$layer\knowledge"
            if (Test-Path -LiteralPath $knowledge) {
                Get-ChildItem -LiteralPath $knowledge -Recurse -File |
                    Where-Object Name -Match '\.(good|bad)\.[a-z0-9]+$' |
                    ForEach-Object {
                        [IO.Path]::GetRelativePath($Root, $_.FullName).Replace('\', '/')
                    }
            }
        }
    ) | Sort-Object
    Test-BodyRoundTrip -Paths $articlePaths -IndexPath $indexPath
    Test-BodyRoundTrip -Paths $samplePaths -IndexPath $indexPath -Samples

    $fixtureRoot = Join-Path $tmp 'neutral'
    New-NeutralArticle -FixtureRoot $fixtureRoot -Layer microsoft -Slug default
    New-NeutralArticle -FixtureRoot $fixtureRoot -Layer community -Slug versioned -Version '"27.."' -Technology javascript -Country dk -Area finance -Title 'Versioned neutral example'
    New-NeutralArticle -FixtureRoot $fixtureRoot -Layer custom -Slug localized -Version 28 -Technology al -Country de -Area service -Title 'Localized neutral example'
    $fixtureIndex = Join-Path $tmp 'neutral-index.json'
    & $generator -BCQualityRoot $fixtureRoot -IndexPath $fixtureIndex | Out-Null

    foreach ($case in @(
        @{ name = 'uppercase'; layers = @('Microsoft'); pattern = 'unique canonical lowercase layer names' },
        @{ name = 'duplicate'; layers = @('microsoft', 'microsoft'); pattern = 'unique canonical lowercase layer names' },
        @{ name = 'unknown'; layers = @('partner'); pattern = 'unique canonical lowercase layer names' },
        @{ name = 'null'; layers = $null; pattern = 'must be an array' }
    )) {
        Test-InvalidEnabledLayers -FixtureRoot $fixtureRoot -CaseName $case.name `
            -Layers $case.layers -ExpectedPattern $case.pattern
    }
    $subsetIndex = Join-Path $tmp 'community-only-index.json'
    & $generator -BCQualityRoot $fixtureRoot -IndexPath $subsetIndex `
        -EnabledLayers @('community') | Out-Null
    $subset = & $search -BCQualityRoot $fixtureRoot -IndexPath $subsetIndex `
        -Domain neutral -EnabledLayers @('community') |
        ConvertFrom-Json
    Assert-Equal $subset.candidateCount 1 'valid EnabledLayers subset builds and is consumable'
    Assert-Sequence $subset.candidates.path @('community/knowledge/neutral/versioned.md') 'valid subset contains only its exact layer'

    $applicable = Invoke-CatalogPages -Arguments @{
        BCQualityRoot = $fixtureRoot
        IndexPath = $fixtureIndex
        Domain = 'neutral'
        BCVersion = 28
        Technologies = @('al', 'javascript')
        Countries = @('dk', 'de')
        ApplicationAreas = @('finance', 'service')
    } -MaxBytes 16000
    Assert-Equal $applicable.candidates.Count 3 'neutral layer/version rows all survive matching context'
    Assert-True (@($applicable.candidates | Where-Object applicability -CEQ applicable).Count -eq 3) 'matching rows are applicable'
    $versioned = $applicable.candidates | Where-Object path -CEQ 'community/knowledge/neutral/versioned.md'
    Assert-Equal $versioned.layer community 'non-default layer survives'
    Assert-Sequence $versioned.'bc-version' @('"27.."') 'original version metadata survives'
    Assert-Equal $versioned.applicability applicable 'lowercase sentinels and positive open range remain applicable'
    Assert-Sequence $versioned.technologies @('javascript') 'non-default technology survives'
    Assert-Sequence $versioned.countries @('dk') 'non-default country survives'
    Assert-Sequence $versioned.'application-area' @('finance') 'non-default application area survives'

    # Metadata validation accepts range bounds wider than Int32, so version
    # matching must compare as bigint rather than coercing the bound down.
    $wideRoot = Join-Path $tmp 'wide-version'
    New-NeutralArticle -FixtureRoot $wideRoot -Layer microsoft -Slug wide-closed -Version '"1..99999999999"'
    New-NeutralArticle -FixtureRoot $wideRoot -Layer microsoft -Slug wide-open -Version '"99999999999.."'
    $wideIndex = Join-Path $tmp 'wide-version-index.json'
    & $generator -BCQualityRoot $wideRoot -IndexPath $wideIndex | Out-Null
    $wide = Invoke-CatalogPages -Arguments @{
        BCQualityRoot = $wideRoot
        IndexPath = $wideIndex
        Domain = 'neutral'
        BCVersion = 28
    } -MaxBytes 16000
    Assert-Sequence $wide.candidates.path @('microsoft/knowledge/neutral/wide-closed.md') 'bc-version bounds beyond Int32 compare without overflow'

    $conditional = Invoke-CatalogPages -Arguments @{
        BCQualityRoot = $fixtureRoot
        IndexPath = $fixtureIndex
        Domain = 'neutral'
        BCVersion = 28
        Technologies = @('al', 'javascript')
    } -MaxBytes 16000
    $conditionalVersioned = $conditional.candidates |
        Where-Object path -CEQ 'community/knowledge/neutral/versioned.md'
    Assert-Equal $conditionalVersioned.applicability conditional 'unknown context produces conditional verdict'
    Assert-Sequence $conditionalVersioned.unknownDimensions @('countries', 'application-area') 'unknown dimensions survive'

    $layerFiltered = Invoke-CatalogPages -Arguments @{
        BCQualityRoot = $fixtureRoot
        IndexPath = $fixtureIndex
        Domain = 'neutral'
        EnabledLayers = @('microsoft')
    } -MaxBytes 16000
    Assert-Equal $layerFiltered.candidates.Count 1 'enabled layer remains a candidate'
    Assert-Equal $layerFiltered.excluded.Count 2 'disabled layers remain explicit'
    Assert-Sequence ($layerFiltered.excluded.layer | Sort-Object) @('community', 'custom') 'excluded rows preserve layer'

    $oldSnapshot = $conditional.snapshot
    Add-Content -LiteralPath (Join-Path $fixtureRoot 'community\knowledge\neutral\versioned.md') -Value ' ' -Encoding utf8NoBOM
    $preparedCatalog = & $search -BCQualityRoot $fixtureRoot -IndexPath $fixtureIndex -Domain neutral |
        ConvertFrom-Json
    Assert-Equal $preparedCatalog.candidateCount 3 'catalog uses the prepared index without rehashing article bodies'
    Assert-Throws {
        & $getArticles -BCQualityRoot $fixtureRoot -IndexPath $fixtureIndex `
            -Paths 'community/knowledge/neutral/versioned.md'
    } 'Selected article hash does not match the prepared index' 'exact retrieval detects selected article changes'
    & $generator -BCQualityRoot $fixtureRoot -IndexPath $fixtureIndex | Out-Null
    Assert-Throws {
        & $search -BCQualityRoot $fixtureRoot -IndexPath $fixtureIndex -Domain neutral -Offset 1 -Snapshot $oldSnapshot
    } 'Snapshot changed' 'continuation cannot cross rebuilt snapshots'

    $largeRoot = Join-Path $tmp 'large-catalog'
    New-NeutralArticle -FixtureRoot $largeRoot -Layer microsoft -Slug huge-title -Title ('T' * 3000)
    $largeIndex = Join-Path $tmp 'large-index.json'
    & $generator -BCQualityRoot $largeRoot -IndexPath $largeIndex | Out-Null
    Assert-Throws {
        & $search -BCQualityRoot $largeRoot -IndexPath $largeIndex -Domain neutral -MaxBytes 1024
    } 'One complete candidates row|Page envelope exceeds' 'oversized catalog row fails without clipping'

    # The shared pager reports the oversized row's identity for any row shape;
    # a row without a path must still reach its explicit offset-based failure.
    . (Join-Path $Root 'tools/Bounded-Results.ps1')
    $pagerHeader = [ordered]@{ version = 2; snapshot = ('0' * 64) }
    foreach ($shape in @(
        @{ name = 'dictionary'; row = [ordered]@{ blob = ('x' * 3000) } },
        @{ name = 'object'; row = [pscustomobject]@{ blob = ('x' * 3000) } }
    )) {
        Assert-Throws {
            ConvertTo-BoundedPage -Header $pagerHeader `
                -Groups ([ordered]@{ rows = @($shape.row) }) -MaxBytes 1024
        } 'One complete rows row plus envelope exceeds MaxBytes=1024 at Offset=0' "oversized pathless $($shape.name) row fails with its offset identity"
    }

    $bodyRoot = Join-Path $tmp 'body-failures'
    New-NeutralArticle -FixtureRoot $bodyRoot -Layer microsoft -Slug huge-body -Description ('x' * 3000)
    New-NeutralArticle -FixtureRoot $bodyRoot -Layer microsoft -Slug broken-link
    New-NeutralArticle -FixtureRoot $bodyRoot -Layer microsoft -Slug continuation-one -Description ('a' * 300)
    New-NeutralArticle -FixtureRoot $bodyRoot -Layer microsoft -Slug continuation-two -Description ('b' * 300)
    New-NeutralArticle -FixtureRoot $bodyRoot -Layer microsoft -Slug invalid-utf8
    New-NeutralArticle -FixtureRoot $bodyRoot -Layer microsoft -Slug sample-one
    New-NeutralArticle -FixtureRoot $bodyRoot -Layer microsoft -Slug sample-two
    Add-Content -LiteralPath (Join-Path $bodyRoot 'microsoft\knowledge\neutral\sample-one.md') `
        -Value '[`sample-one.good.al`](sample-one.good.al)' -Encoding utf8NoBOM
    Add-Content -LiteralPath (Join-Path $bodyRoot 'microsoft\knowledge\neutral\sample-two.md') `
        -Value '[`sample-two.good.al`](sample-two.good.al)' -Encoding utf8NoBOM
    Set-Content -LiteralPath (Join-Path $bodyRoot 'microsoft\knowledge\neutral\sample-one.good.al') `
        -Value ('a' * 900) -Encoding utf8NoBOM
    Set-Content -LiteralPath (Join-Path $bodyRoot 'microsoft\knowledge\neutral\sample-two.good.al') `
        -Value ('b' * 900) -Encoding utf8NoBOM
    $bodyIndex = Join-Path $tmp 'body-index.json'
    & $generator -BCQualityRoot $bodyRoot -IndexPath $bodyIndex | Out-Null
    Assert-Throws {
        & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex `
            -Paths 'microsoft/knowledge/neutral/huge-body.md' -MaxBytes 1024
    } 'No complete body plus continuation fits' 'oversized body fails without truncation'
    Assert-Throws {
        & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex -Paths '../outside.md'
    } 'Invalid knowledge path' 'unsafe requested path fails'
    Assert-Throws {
        & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex `
            -Paths 'microsoft/knowledge/neutral/huge-body.md' -EnabledLayers community
    } 'Layer disabled' 'disabled article layer fails'
    Assert-Throws {
        & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex -Paths @(
            'microsoft/knowledge/neutral/huge-body.md',
            'microsoft/knowledge/neutral/huge-body.md'
        )
    } 'Duplicate requested path' 'duplicate exact paths fail'

    $brokenSample = Join-Path $bodyRoot 'microsoft\knowledge\neutral\broken-link.good.al'
    Set-Content -LiteralPath $brokenSample -Value 'codeunit 1 Neutral { }' -Encoding utf8NoBOM
    Assert-Throws {
        & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex `
            -Paths 'microsoft/knowledge/neutral/broken-link.good.al' -Samples
    } 'Sample is not linked' 'unlinked sample fails'

    $sampleContinuationPaths = @(
        'microsoft/knowledge/neutral/sample-one.good.al',
        'microsoft/knowledge/neutral/sample-two.good.al'
    )
    $firstSamplePage = & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex `
        -Paths $sampleContinuationPaths -Samples -MaxBytes 1600 |
        ConvertFrom-Json
    Assert-True (-not $firstSamplePage.complete) 'bounded sample batch produces continuation'
    Assert-Sequence $firstSamplePage.remainingPaths @('microsoft/knowledge/neutral/sample-two.good.al') 'sample continuation preserves pending path'
    Add-Content -LiteralPath (Join-Path $bodyRoot 'microsoft\knowledge\neutral\sample-two.good.al') `
        -Value 'changed' -Encoding utf8NoBOM
    Assert-Throws {
        & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex `
            -Paths @($firstSamplePage.remainingPaths) -Samples `
            -Snapshot $firstSamplePage.continuation.snapshot
    } 'Article snapshot changed' 'sample continuation rejects a changed pending sample'

    $continuationPaths = @(
        'microsoft/knowledge/neutral/continuation-one.md',
        'microsoft/knowledge/neutral/continuation-two.md'
    )
    $firstBodyPage = & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex `
        -Paths $continuationPaths -MaxBytes 1300 |
        ConvertFrom-Json
    Assert-True (-not $firstBodyPage.complete) 'bounded article batch produces continuation'
    Assert-Throws {
        & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex `
            -Paths @($firstBodyPage.remainingPaths) -Snapshot ('0' * 64)
    } 'Article snapshot changed' 'wrong article continuation snapshot fails'
    $neutralCatalog = & $search -BCQualityRoot $bodyRoot -IndexPath $bodyIndex -Domain neutral | ConvertFrom-Json
    Assert-Throws {
        & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex `
            -Paths $continuationPaths -Snapshot $neutralCatalog.snapshot
    } 'Omit -Snapshot when requesting a new chunk; a Search-Knowledge catalog snapshot is never valid here' 'catalog snapshot on a new article chunk names the recovery'
    foreach ($helper in @($search, $getArticles)) {
        foreach ($parameter in (Get-Command $helper).Parameters.Keys | Where-Object { $_ -notin [Management.Automation.PSCmdlet]::CommonParameters }) {
            $description = (Get-Help $helper -Parameter $parameter).description | Out-String
            Assert-True (-not [string]::IsNullOrWhiteSpace($description)) "$(Split-Path $helper -Leaf) documents -$parameter"
        }
    }
    $snapshotHelp = (Get-Help $getArticles -Parameter Snapshot).description | Out-String
    Assert-True ($snapshotHelp -match 'Continuation only' -and $snapshotHelp -match 'Search-Knowledge') 'article -Snapshot help says it is continuation-only and rejects catalog snapshots'
    $defaultHelp = Get-Help $getArticles | Out-String -Width 400
    Assert-True ($defaultHelp -match 'Snapshot is continuation-only' -and $defaultHelp -match 'catalog snapshot is always rejected') 'default help view (as shown by -?) carries the -Snapshot guidance'
    Add-Content -LiteralPath (Join-Path $bodyRoot 'microsoft\knowledge\neutral\continuation-two.md') -Value 'changed' -Encoding utf8NoBOM
    Assert-Throws {
        & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex `
            -Paths @($firstBodyPage.remainingPaths) -Snapshot $firstBodyPage.continuation.snapshot
    } 'Selected article hash does not match the prepared index' 'article continuation rejects a changed remaining body'

    Test-DiscoveryTrace -IndexPath $indexPath -TraceDirectory (Join-Path $tmp 'trace')

    $invalidUtf8 = Join-Path $bodyRoot 'microsoft\knowledge\neutral\invalid-utf8.md'
    $indexedBytes = [IO.File]::ReadAllBytes($invalidUtf8)
    [IO.File]::WriteAllBytes($invalidUtf8, [byte[]]@($indexedBytes + @(0xc3, 0x28)))
    Assert-Throws {
        & $getArticles -BCQualityRoot $bodyRoot -IndexPath $bodyIndex `
            -Paths 'microsoft/knowledge/neutral/invalid-utf8.md'
    } 'Knowledge file is not valid strict UTF-8' 'invalid UTF-8 fails'

    Write-Host "Knowledge retrieval check PASSED: $($articlePaths.Count) articles and $($samplePaths.Count) samples round-tripped; catalog union was lossless and bounded." -ForegroundColor Green
}
finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
