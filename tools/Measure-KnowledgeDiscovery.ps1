<#
.SYNOPSIS
    Measures how agents discover BCQuality knowledge.

.DESCRIPTION
    -Offline computes a deterministic, model-free upper bound: whether each
    expected article is reachable in its domain catalog (-Technologies al,
    other dimensions omitted) and whether the CI keyword ranker places it in
    the top 10 for its own anti-pattern sample. It covers the selected review
    fixtures and every paired article in a review-leaf domain, plus the
    plain-language question set.

    -RunDirectory classifies a completed, traced run. Each invocation's output
    is validated with the existing acceptance gates; only validated citations
    count. Every expected-but-uncited article is classified from the
    invocation's BCQUALITY_DISCOVERY_TRACE records. No model is invoked.

    Both modes write discovery-report.json and discovery-report.md. The run
    layout is documented in evaluation/README.md.
#>
#requires -Version 7.2
[CmdletBinding(DefaultParameterSetName = 'Run')]
param(
    [string] $Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path,
    [string] $CasesPath,
    [string] $QuestionsPath,
    [Parameter(Mandatory, ParameterSetName = 'Offline')] [switch] $Offline,
    [Parameter(ParameterSetName = 'Offline')] [string] $IndexPath,
    [Parameter(Mandatory, ParameterSetName = 'Run')] [string] $RunDirectory,
    [string] $OutputDirectory
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Root = (Resolve-Path -LiteralPath $Root).Path
if (-not $QuestionsPath) {
    $QuestionsPath = Join-Path $Root 'evaluation/discovery/questions.json'
}
. (Join-Path $PSScriptRoot 'Review-FixtureText.ps1')
. (Join-Path $PSScriptRoot 'Review-FixtureRanking.ps1')

$classOrder = @(
    'cited', 'not-covered', 'filtered-by-applicability', 'not-surfaced',
    'not-selected', 'request-failed', 'not-delivered', 'opened-not-cited'
)
$layerRanks = @{ microsoft = 1; community = 2; custom = 3 }

function Get-Sha256Hex {
    param([byte[]] $Bytes)
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

function Get-FileSha256 {
    param([string] $Path)
    return Get-Sha256Hex -Bytes ([IO.File]::ReadAllBytes($Path))
}

function Get-EstimatedTokens {
    param([long] $Bytes)
    return [long][Math]::Ceiling($Bytes / 4.0)
}

function Read-JsonFile {
    param([string] $Path, [string] $Label)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "$Label not found: $Path"
    }
    try {
        return Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json -Depth 100
    }
    catch {
        throw "$Label is not valid JSON: $Path. $($_.Exception.Message)"
    }
}

function Test-HasProperty {
    param([object] $Object, [string] $Name)
    return $null -ne $Object -and $Object.PSObject.Properties.Name -ccontains $Name
}

function Get-TermSet {
    param([string] $Text)
    $set = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($term in ($Text.ToLowerInvariant() -split '[^a-z0-9]+')) {
        if ($term.Length -ge 4) {
            $set.Add($term) | Out-Null
        }
    }
    return , $set
}

function Read-QuestionSet {
    param([string] $Path, [hashtable] $IndexByPath)

    $document = Read-JsonFile -Path $Path -Label 'Question set'
    $problems = [Collections.Generic.List[string]]::new()
    if (-not (Test-HasProperty $document 'version') -or $document.version -ne 1) {
        $problems.Add('Question set version must be 1.')
    }
    $ids = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $items = @(if (Test-HasProperty $document 'questions') { $document.questions })
    if (-not $items.Count) {
        $problems.Add('Question set must contain a non-empty questions array.')
    }
    foreach ($item in $items) {
        $id = if (Test-HasProperty $item 'id') { [string]$item.id } else { '' }
        foreach ($name in $item.PSObject.Properties.Name) {
            if ($name -cnotin 'id', 'kind', 'question', 'context', 'expected', 'acceptable') {
                $problems.Add("${id}: unknown property '$name'.")
            }
        }
        if ($id -cnotmatch '^[a-z0-9]+(-[a-z0-9]+)*$' -or -not $ids.Add($id)) {
            $problems.Add("Question id must be unique lowercase kebab-case: '$id'.")
        }
        $kind = if (Test-HasProperty $item 'kind') { [string]$item.kind } else { '' }
        if ($kind -cnotin 'design', 'knowledge', 'gap') {
            $problems.Add("${id}: kind must be design, knowledge or gap.")
        }
        if (-not (Test-HasProperty $item 'question') -or $item.question -isnot [string] -or
            [string]::IsNullOrWhiteSpace($item.question)) {
            $problems.Add("${id}: question must be a non-empty string.")
        }
        if (Test-HasProperty $item 'context') {
            if ($item.context -isnot [pscustomobject]) {
                $problems.Add("${id}: context must be an object.")
            }
            else {
                foreach ($name in $item.context.PSObject.Properties.Name) {
                    if ($name -cnotin 'bc-version', 'technologies', 'countries', 'application-area') {
                        $problems.Add("${id}: unknown context dimension '$name'.")
                    }
                }
            }
        }
        $expected = @(if (Test-HasProperty $item 'expected') { $item.expected })
        $acceptable = @(if (Test-HasProperty $item 'acceptable') { $item.acceptable })
        if ($kind -ceq 'gap' -and ($expected.Count -or $acceptable.Count)) {
            $problems.Add("${id}: gap questions must not list expected or acceptable articles.")
        }
        if ($kind -cne 'gap' -and -not $expected.Count) {
            $problems.Add("${id}: non-gap questions require expected articles.")
        }
        $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($path in @($expected + $acceptable)) {
            if ($path -isnot [string] -or -not $IndexByPath.ContainsKey($path)) {
                $problems.Add("${id}: article is not in the prepared index: $path")
            }
            elseif (-not $seen.Add($path)) {
                $problems.Add("${id}: article listed twice: $path")
            }
        }
    }
    if ($problems.Count) {
        throw "Question set validation failed: $($problems -join ' ')"
    }
    return $items
}

function Get-QuestionOverlap {
    param([object] $Question, [hashtable] $IndexByPath)

    $expected = @(if (Test-HasProperty $Question 'expected') { $Question.expected })
    if (-not $expected.Count) {
        return $null
    }
    $questionTerms = Get-TermSet -Text ([string]$Question.question)
    $articleTerms = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($path in $expected) {
        $row = $IndexByPath[$path]
        foreach ($term in (Get-TermSet -Text ("$($row.title) $(@($row.keywords) -join ' ') $([IO.Path]::GetFileNameWithoutExtension($path))"))) {
            $articleTerms.Add($term) | Out-Null
        }
    }
    $shared = @($articleTerms | Where-Object { $questionTerms.Contains($_) } | Sort-Object)
    return [ordered]@{
        sharedTerms = $shared
        ratio = if ($articleTerms.Count) { [Math]::Round($shared.Count / $articleTerms.Count, 3) } else { 0 }
    }
}

function Read-Index {
    param([string] $Path)
    $index = Read-JsonFile -Path $Path -Label 'Knowledge index'
    $byPath = @{}
    foreach ($row in @($index.articles)) {
        $byPath[[string]$row.path] = $row
    }
    return [pscustomobject]@{
        index = $index
        byPath = $byPath
        sha256 = Get-FileSha256 -Path $Path
    }
}

function Get-CatalogRows {
    param([string] $BCQualityRoot, [string] $IndexFile, [string] $Domain)

    $search = Join-Path $PSScriptRoot 'Search-Knowledge.ps1'
    $rows = [Collections.Generic.List[object]]::new()
    $offset = 0
    $snapshot = ''
    do {
        $arguments = @{
            BCQualityRoot = $BCQualityRoot
            IndexPath = $IndexFile
            Domain = $Domain
            Technologies = @('al')
            Offset = $offset
        }
        if ($snapshot) { $arguments.Snapshot = $snapshot }
        $page = & $search @arguments | ConvertFrom-Json
        foreach ($row in @($page.candidates)) { $rows.Add($row) }
        if (-not $page.complete) {
            $offset = $page.continuation.offset
            $snapshot = $page.continuation.snapshot
        }
    } while (-not $page.complete)
    return $rows.ToArray()
}

function Get-RankerArticles {
    param([object] $Index, [string] $Domain)

    # Same candidate set as Test-ReviewFixtures.ps1's per-case cutoff.
    return @(
        @($Index.articles) |
            Where-Object domain -eq $Domain |
            Sort-Object @{ Expression = { $layerRanks[[string]$_.layer] }; Descending = $true }, path |
            Group-Object { [IO.Path]::GetFileName([string]$_.path) } |
            ForEach-Object { $_.Group | Select-Object -First 1 } |
            Sort-Object path
    )
}

function Get-RequestContextLabel {
    param([object] $Record)

    $parts = [Collections.Generic.List[string]]::new()
    if ((Test-HasProperty $Record 'context') -and $null -ne $Record.context) {
        foreach ($property in $Record.context.PSObject.Properties) {
            $parts.Add("$($property.Name)=$(@($property.Value) -join ',')")
        }
    }
    if ((Test-HasProperty $Record 'excludeConditional') -and $Record.excludeConditional) {
        $parts.Add('excludeConditional')
    }
    if (Test-HasProperty $Record 'enabledLayers') {
        $layers = @($Record.enabledLayers | Sort-Object)
        if (($layers -join ',') -cne 'community,custom,microsoft') { $parts.Add("layers=$($layers -join ',')") }
    }
    if (-not $parts.Count) { return 'no context' }
    return $parts -join '; '
}

function Read-DiscoveryTrace {
    param([string] $Path, [string] $SchemaPath)

    $result = [ordered]@{
        valid = $true
        problem = ''
        catalogCalls = 0
        domainsCalls = 0
        articleCalls = 0
        sampleCalls = 0
        failedCalls = 0
        nativeReads = 0
        nativeIndexRead = $false
        catalogBytes = [long]0
        bodyBytes = [long]0
        indexSha256 = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        searchedDomains = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        domainRequests = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
        surfaced = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        excludedByConfiguration = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        requested = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        failedRequested = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        unknownDomains = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        delivered = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        # No helper call is a legitimate trace (for example a not-applicable leaf).
        return [pscustomobject]$result
    }
    $canValidate = (Get-Command Test-Json).Parameters.ContainsKey('SchemaFile')
    $coverage = @{}
    $lineNumber = 0
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        $lineNumber++
        if (-not $line) { continue }
        if ($canValidate -and -not ($line | Test-Json -SchemaFile $SchemaPath -ErrorAction SilentlyContinue)) {
            $result.valid = $false
            $result.problem = "trace line $lineNumber does not satisfy the discovery-trace schema"
            return [pscustomobject]$result
        }
        $record = $line | ConvertFrom-Json
        if ($record.tool -ceq 'native-read') {
            $result.nativeReads++
            if (([string]$record.path -replace '\\', '/') -match '(^|/)knowledge-index\.json$') {
                $result.nativeIndexRead = $true
            }
            continue
        }
        if ((Test-HasProperty $record 'failed') -and $record.failed) {
            $result.failedCalls++
            if ((Test-HasProperty $record 'kind') -and $record.kind -ceq 'articles') {
                foreach ($path in @($record.requested)) { $result.failedRequested.Add([string]$path) | Out-Null }
            }
            continue
        }
        $result.indexSha256.Add([string]$record.preparedIndexSha256) | Out-Null
        if ($record.tool -ceq 'domains') {
            $result.domainsCalls++
            $result.catalogBytes += [long]$record.bytes
            continue
        }
        if ($record.tool -ceq 'catalog') {
            if ((Test-HasProperty $record 'domainKnown') -and -not $record.domainKnown) {
                $result.unknownDomains.Add([string]$record.domain) | Out-Null
            }
            $result.catalogCalls++
            $result.catalogBytes += [long]$record.bytes
            $result.searchedDomains.Add([string]$record.domain) | Out-Null
            foreach ($row in @($record.candidates)) { $result.surfaced.Add([string]$row.path) | Out-Null }
            foreach ($path in @($record.excludedByConfiguration)) { $result.excludedByConfiguration.Add([string]$path) | Out-Null }
            # One catalog request is one snapshot (domain, layers, context and
            # filters); completion is tracked per request, never per domain.
            $key = "$($record.domain)`n$($record.snapshot)"
            if (-not $coverage.ContainsKey($key)) {
                $coverage[$key] = [pscustomobject]@{
                    domain = [string]$record.domain
                    context = Get-RequestContextLabel -Record $record
                    total = [int]$record.totalCount
                    rows = [Collections.Generic.HashSet[int]]::new()
                }
            }
            for ($i = 0; $i -lt [int]$record.returnedCount; $i++) {
                $coverage[$key].rows.Add([int]$record.offset + $i) | Out-Null
            }
        }
        else {
            if ($record.kind -ceq 'samples') { $result.sampleCalls++ } else { $result.articleCalls++ }
            $result.bodyBytes += [long]$record.bytes
            if ($record.kind -ceq 'articles') {
                foreach ($path in @($record.requested)) { $result.requested.Add([string]$path) | Out-Null }
                foreach ($item in @($record.delivered)) { $result.delivered[[string]$item.path] = $item }
            }
        }
    }
    foreach ($entry in $coverage.Values) {
        if (-not $result.domainRequests.ContainsKey($entry.domain)) {
            $result.domainRequests[$entry.domain] = [Collections.Generic.List[object]]::new()
        }
        $result.domainRequests[$entry.domain].Add([pscustomobject]@{
            complete = ($entry.rows.Count -eq $entry.total)
            context = $entry.context
        })
    }
    if ($result.indexSha256.Count -gt 1) {
        $result.valid = $false
        $result.problem = 'trace spans more than one prepared index'
    }
    return [pscustomobject]$result
}

function Get-CitedPaths {
    param([object] $Report)

    $paths = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $stack = [Collections.Generic.Stack[object]]::new()
    $stack.Push($Report)
    while ($stack.Count) {
        $current = $stack.Pop()
        if (Test-HasProperty $current 'findings') {
            foreach ($finding in @($current.findings)) {
                foreach ($reference in @($finding.references)) { $paths.Add([string]$reference.path) | Out-Null }
            }
        }
        if (Test-HasProperty $current 'sub-results') {
            foreach ($child in @($current.'sub-results')) { $stack.Push($child) }
        }
        if ((Test-HasProperty $current 'references') -and -not (Test-HasProperty $current 'findings')) {
            foreach ($reference in @($current.references)) { $paths.Add([string]$reference.path) | Out-Null }
        }
    }
    return , $paths
}

function Get-MissClass {
    param([string] $Path, [hashtable] $IndexByPath, [object] $Trace, $Cited)

    if ($Cited.Contains($Path)) { return @('cited', '') }
    if (-not $IndexByPath.ContainsKey($Path)) { return @('not-covered', 'absent from the prepared index') }
    if ($Trace.delivered.ContainsKey($Path)) { return @('opened-not-cited', '') }
    if ($Trace.requested.Contains($Path)) { return @('not-delivered', 'requested but no complete body was delivered') }
    if ($Trace.failedRequested.Contains($Path)) { return @('request-failed', 'requested, but every helper call for it failed') }
    if ($Trace.surfaced.Contains($Path)) { return @('not-selected', '') }
    if ($Trace.excludedByConfiguration.Contains($Path)) { return @('filtered-by-applicability', 'configuration') }
    $domain = [string]$IndexByPath[$Path].domain
    if ($Trace.domainRequests.ContainsKey($domain)) {
        $requests = @($Trace.domainRequests[$domain])
        $complete = @($requests | Where-Object complete)
        $contexts = (@($complete | ForEach-Object context | Sort-Object -Unique) -join ' | ')
        if ($complete.Count -eq $requests.Count) {
            # Every request for this domain was fully paged and none returned the article.
            return @('filtered-by-applicability', "applicability ($contexts)")
        }
        if ($complete.Count) {
            return @('not-surfaced', "catalog paging incomplete; ambiguous: a complete request ($contexts) also omitted it")
        }
        return @('not-surfaced', 'catalog paging incomplete')
    }
    if ($Trace.searchedDomains.Contains($domain)) { return @('not-surfaced', 'catalog paging incomplete') }
    $notes = @('domain not searched')
    if ($Trace.unknownDomains.Count) { $notes += 'unknown-domain-searched: ' + (@($Trace.unknownDomains | Sort-Object) -join ', ') }
    if ($Trace.nativeIndexRead) { $notes += 'index-read-natively' }
    return @('not-surfaced', ($notes -join '; '))
}

function New-DomainRow {
    param([string] $Domain)
    $classes = [ordered]@{}
    foreach ($name in $classOrder) { $classes[$name] = 0 }
    return [ordered]@{
        domain = $Domain
        positives = 0
        expected = 0
        inCatalog = 0
        requested = 0
        delivered = 0
        cited = 0
        discoveryRate = $null
        classes = $classes
        cleanControls = 0
        cleanControlsWithCitations = 0
        unexpectedCitations = 0
    }
}

function Format-Rate {
    param($Value)
    if ($null -eq $Value) { return 'n/a' }
    return '{0:P0}' -f [double]$Value
}

function Write-Reports {
    param([Collections.IDictionary] $Report, [string] $Directory)

    New-Item -ItemType Directory -Force -Path $Directory | Out-Null
    $Report | ConvertTo-Json -Depth 20 |
        Set-Content -LiteralPath (Join-Path $Directory 'discovery-report.json') -Encoding utf8NoBOM

    $md = [Text.StringBuilder]::new()
    $null = $md.AppendLine('# Knowledge discovery report').AppendLine()
    foreach ($key in $Report.header.Keys) {
        $value = $Report.header[$key]
        if ($value -is [Collections.IDictionary] -or $value -is [pscustomobject]) {
            $value = ConvertTo-Json -InputObject $value -Depth 6 -Compress
        }
        elseif ($null -eq $value) {
            $value = 'unavailable'
        }
        $null = $md.AppendLine("- **${key}:** $value")
    }
    $null = $md.AppendLine()

    if ($Report.mode -ceq 'offline') {
        $null = $md.AppendLine('## Offline upper bound (no model)').AppendLine()
        $null = $md.AppendLine('| Domain | Selected | In catalog | Ranker top 10 | Paired | In catalog | Ranker top 10 |')
        $null = $md.AppendLine('|---|---:|---:|---:|---:|---:|---:|')
        foreach ($row in $Report.domains) {
            $null = $md.AppendLine("| $($row.domain) | $($row.selected.expected) | $($row.selected.inCatalog) | $($row.selected.rankedTop10) | $($row.paired.expected) | $($row.paired.inCatalog) | $($row.paired.rankedTop10) |")
        }
        $t = $Report.totals
        $null = $md.AppendLine("| **Total** | $($t.selected.expected) | $($t.selected.inCatalog) ($(Format-Rate $t.selected.inCatalogRate)) | $($t.selected.rankedTop10) ($(Format-Rate $t.selected.rankedTop10Rate)) | $($t.paired.expected) | $($t.paired.inCatalog) ($(Format-Rate $t.paired.inCatalogRate)) | $($t.paired.rankedTop10) ($(Format-Rate $t.paired.rankedTop10Rate)) |")
        $null = $md.AppendLine()
        if ($Report.questions) {
            $null = $md.AppendLine('## Plain-language questions (catalog reachability)').AppendLine()
            $null = $md.AppendLine('| Question | Kind | Expected | In catalog | Term overlap |')
            $null = $md.AppendLine('|---|---|---:|---:|---:|')
            foreach ($q in $Report.questions.items) {
                $overlap = if ($q.overlap) { $q.overlap.ratio } else { 'n/a' }
                $null = $md.AppendLine("| $($q.id) | $($q.kind) | $($q.expected) | $($q.inCatalog) | $overlap |")
            }
            $null = $md.AppendLine()
        }
    }
    else {
        $null = $md.AppendLine('## Review fixtures').AppendLine()
        $null = $md.AppendLine('| Domain | Positives | Expected | In catalog | Requested | Delivered | Cited | Rate | Filtered | Not surfaced | Not selected | Request failed | Not delivered | Opened, not cited | Not covered | Clean w/ citations | Unexpected |')
        $null = $md.AppendLine('|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|')
        foreach ($row in @($Report.domains) + @($Report.totals.fixtures)) {
            $c = $row.classes
            $null = $md.AppendLine("| $($row.domain) | $($row.positives) | $($row.expected) | $($row.inCatalog) | $($row.requested) | $($row.delivered) | $($row.cited) | $(Format-Rate $row.discoveryRate) | $($c.'filtered-by-applicability') | $($c.'not-surfaced') | $($c.'not-selected') | $($c.'request-failed') | $($c.'not-delivered') | $($c.'opened-not-cited') | $($c.'not-covered') | $($row.cleanControlsWithCitations)/$($row.cleanControls) | $($row.unexpectedCitations) |")
        }
        $null = $md.AppendLine()
        if ($Report.questions -and @($Report.questions.byKind).Count) {
            $null = $md.AppendLine('## Plain-language questions').AppendLine()
            $null = $md.AppendLine('| Kind | Questions | Expected | In catalog | Delivered | Cited | Rate | Gap/false citations | Domains searched (avg) |')
            $null = $md.AppendLine('|---|---:|---:|---:|---:|---:|---:|---:|---:|')
            foreach ($row in $Report.questions.byKind) {
                $null = $md.AppendLine("| $($row.kind) | $($row.questions) | $($row.expected) | $($row.inCatalog) | $($row.delivered) | $($row.cited) | $(Format-Rate $row.discoveryRate) | $($row.falseCitations) | $($row.domainsSearchedAverage) |")
            }
            $null = $md.AppendLine()
        }
        $cost = $Report.cost
        $null = $md.AppendLine('## Cost').AppendLine()
        $null = $md.AppendLine('| Invocations | Domain-list calls | Catalog calls | Article calls | Sample calls | Failed helper calls | Native reads | Catalog bytes | Body bytes | Estimated helper tokens | Host input tokens | Host output tokens | AI credits | Host tool calls | Self-validation calls | Wall seconds |')
        $null = $md.AppendLine('|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|')
        $null = $md.AppendLine("| $($cost.invocations) | $($cost.domainsCalls) | $($cost.catalogCalls) | $($cost.articleCalls) | $($cost.sampleCalls) | $($cost.failedCalls) | $($cost.nativeReads) | $($cost.catalogBytes) | $($cost.bodyBytes) | $($cost.estimatedHelperTokens) | $($cost.host.inputTokens ?? 'unavailable') | $($cost.host.outputTokens ?? 'unavailable') | $($cost.host.aiCredits ?? 'unavailable') | $($cost.host.toolCalls ?? 'unavailable') | $($cost.host.selfValidationCalls ?? 'unavailable') | $($cost.host.wallSeconds ?? 'unavailable') |")
        $null = $md.AppendLine().AppendLine('Estimated helper tokens are helper output bytes / 4. Host values are reported only from host evidence. Native reads count native-read trace records (host log or self-report).').AppendLine()
        if (@($Report.invalidCauses).Count) {
            $null = $md.AppendLine('## Invalid outputs by cause').AppendLine()
            $null = $md.AppendLine('| Count | Most specific cause |')
            $null = $md.AppendLine('|---:|---|')
            foreach ($cause in $Report.invalidCauses) {
                $null = $md.AppendLine("| $($cause.count) | $($cause.cause -replace '\|', '&#124;') |")
            }
            $null = $md.AppendLine()
        }
        if (@($Report.excluded).Count) {
            $null = $md.AppendLine('## Excluded invocations').AppendLine()
            foreach ($item in $Report.excluded) {
                $null = $md.AppendLine("- $($item.invocation) ($($item.id)): $($item.status) — $($item.reason)")
            }
            $null = $md.AppendLine()
        }
    }
    if (@($Report.misses).Count) {
        $null = $md.AppendLine('## Misses').AppendLine()
        if ($Report.mode -ceq 'run') {
            $null = $md.AppendLine('| Source | Case | Invocation | Repeat | Expected article | Class | Reason |')
            $null = $md.AppendLine('|---|---|---|---:|---|---|---|')
            foreach ($miss in $Report.misses) {
                $null = $md.AppendLine("| $($miss.source) | $($miss.id) | $($miss.invocation) | $($miss.repeat) | $($miss.expected) | $($miss.class) | $($miss.reason) |")
            }
        }
        else {
            $null = $md.AppendLine('| Source | Case | Expected article | Class | Reason |')
            $null = $md.AppendLine('|---|---|---|---|---|')
            foreach ($miss in $Report.misses) {
                $null = $md.AppendLine("| $($miss.source) | $($miss.id) | $($miss.expected) | $($miss.class) | $($miss.reason) |")
            }
        }
    }
    Set-Content -LiteralPath (Join-Path $Directory 'discovery-report.md') -Value $md.ToString().TrimEnd() -Encoding utf8NoBOM
}

function Read-Cases {
    param([string] $Path)
    $document = Read-JsonFile -Path $Path -Label 'Cases file'
    if ($document.version -ne 1 -or -not (Test-HasProperty $document 'cases')) {
        throw "Cases file must be version 1 output of Test-ReviewFixtures.ps1 -CasesPath: $Path"
    }
    return @($document.cases)
}

# ---------------------------------------------------------------------------
# Offline mode
# ---------------------------------------------------------------------------
if ($Offline) {
    if (-not $CasesPath) {
        throw 'Offline mode requires -CasesPath from Test-ReviewFixtures.ps1.'
    }
    if (-not $OutputDirectory) {
        throw 'Offline mode requires -OutputDirectory.'
    }
    $temporary = $null
    if (-not $IndexPath) {
        $temporary = Join-Path ([IO.Path]::GetTempPath()) ("bcquality_discovery_" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $temporary | Out-Null
        $IndexPath = Join-Path $temporary 'knowledge-index.json'
        & (Join-Path $PSScriptRoot 'Build-KnowledgeIndex.ps1') -BCQualityRoot $Root -IndexPath $IndexPath | Out-Null
    }
    try {
        $prepared = Read-Index -Path $IndexPath
        $cases = Read-Cases -Path $CasesPath
        $domains = @($cases | ForEach-Object { [string]$_.domain } | Sort-Object -Unique)
        $catalogByDomain = @{}
        $rankerByDomain = @{}
        foreach ($domain in $domains) {
            $catalogByDomain[$domain] = [Collections.Generic.HashSet[string]]::new(
                [string[]]@(Get-CatalogRows -BCQualityRoot $Root -IndexFile $IndexPath -Domain $domain | ForEach-Object path),
                [StringComparer]::Ordinal
            )
            $rankerByDomain[$domain] = Get-RankerArticles -Index $prepared.index -Domain $domain
        }

        $misses = [Collections.Generic.List[object]]::new()
        function Measure-Pair {
            param([string] $Domain, [string] $ArticlePath, [string] $SamplePath, [string] $Context, [bool] $KeepComments, [string] $Source, [string] $Id)

            $text = ConvertTo-ReviewFixtureText -Text (Get-Content -LiteralPath (Join-Path $Root $SamplePath) -Raw) -KeepComments:$KeepComments
            if ($Context) { $text += " $Context" }
            $ranked = @(Get-RankedArticles -Articles $rankerByDomain[$Domain] -CaseText $text | ForEach-Object { [string]$_.path })
            $inCatalog = $catalogByDomain[$Domain].Contains($ArticlePath)
            $top = $ranked -ccontains $ArticlePath
            if (-not $inCatalog -or -not $top) {
                $misses.Add([ordered]@{
                    source = $Source
                    id = $Id
                    expected = $ArticlePath
                    class = if (-not $inCatalog) { 'not-in-catalog' } else { 'outside-ranker-top-10' }
                    reason = if (-not $inCatalog) { 'absent from domain catalog with technologies=al' } else { 'CI keyword ranker' }
                })
            }
            return [pscustomobject]@{ inCatalog = $inCatalog; top = $top }
        }

        $rows = [ordered]@{}
        foreach ($domain in $domains) {
            $rows[$domain] = [ordered]@{
                domain = $domain
                selected = [ordered]@{ expected = 0; inCatalog = 0; rankedTop10 = 0 }
                paired = [ordered]@{ expected = 0; inCatalog = 0; rankedTop10 = 0 }
            }
        }
        $selectedPaths = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($case in @($cases | Where-Object { @($_.expected).Count })) {
            $article = [string]$case.expected[0]
            $selectedPaths.Add($article) | Out-Null
            $context = if (Test-HasProperty $case 'context') { [string]$case.context } else { '' }
            $keep = (Test-HasProperty $case 'keepComments') -and $case.keepComments
            $measure = Measure-Pair -Domain $case.domain -ArticlePath $article -SamplePath $case.input -Context $context -KeepComments $keep -Source 'selected' -Id $case.id
            $row = $rows[[string]$case.domain].selected
            $row.expected++
            if ($measure.inCatalog) { $row.inCatalog++ }
            if ($measure.top) { $row.rankedTop10++ }
        }
        # Every paired article of a review-leaf domain, using its own bad sample
        # without registration context: the optimistic upper bound.
        foreach ($domain in $domains) {
            foreach ($article in $rankerByDomain[$domain]) {
                $path = [string]$article.path
                $bad = $path -replace '\.md$', '.bad.al'
                if (-not (Test-Path -LiteralPath (Join-Path $Root $bad) -PathType Leaf) -or
                    -not (Test-Path -LiteralPath (Join-Path $Root ($path -replace '\.md$', '.good.al')) -PathType Leaf)) {
                    continue
                }
                $measure = Measure-Pair -Domain $domain -ArticlePath $path -SamplePath $bad -Context '' -KeepComments $false -Source 'paired' -Id ([IO.Path]::GetFileNameWithoutExtension($path))
                $row = $rows[$domain].paired
                $row.expected++
                if ($measure.inCatalog) { $row.inCatalog++ }
                if ($measure.top) { $row.rankedTop10++ }
            }
        }

        $totals = [ordered]@{}
        foreach ($population in 'selected', 'paired') {
            $expected = ($rows.Values | ForEach-Object { $_[$population].expected } | Measure-Object -Sum).Sum
            $inCatalog = ($rows.Values | ForEach-Object { $_[$population].inCatalog } | Measure-Object -Sum).Sum
            $top = ($rows.Values | ForEach-Object { $_[$population].rankedTop10 } | Measure-Object -Sum).Sum
            $totals[$population] = [ordered]@{
                expected = $expected
                inCatalog = $inCatalog
                inCatalogRate = if ($expected) { [Math]::Round($inCatalog / $expected, 4) } else { $null }
                rankedTop10 = $top
                rankedTop10Rate = if ($expected) { [Math]::Round($top / $expected, 4) } else { $null }
            }
        }

        $questionReport = $null
        if (Test-Path -LiteralPath $QuestionsPath -PathType Leaf) {
            $questions = Read-QuestionSet -Path $QuestionsPath -IndexByPath $prepared.byPath
            $items = foreach ($question in $questions) {
                $expected = @(if (Test-HasProperty $question 'expected') { $question.expected })
                $inCatalog = 0
                foreach ($path in $expected) {
                    $domain = [string]$prepared.byPath[$path].domain
                    if (-not $catalogByDomain.ContainsKey($domain)) {
                        $catalogByDomain[$domain] = [Collections.Generic.HashSet[string]]::new(
                            [string[]]@(Get-CatalogRows -BCQualityRoot $Root -IndexFile $IndexPath -Domain $domain | ForEach-Object path),
                            [StringComparer]::Ordinal
                        )
                    }
                    if ($catalogByDomain[$domain].Contains($path)) { $inCatalog++ }
                }
                [ordered]@{
                    id = [string]$question.id
                    kind = [string]$question.kind
                    expected = $expected.Count
                    inCatalog = $inCatalog
                    overlap = Get-QuestionOverlap -Question $question -IndexByPath $prepared.byPath
                }
            }
            $questionReport = [ordered]@{
                questionSetSha256 = Get-FileSha256 -Path $QuestionsPath
                items = @($items)
            }
        }

        $report = [ordered]@{
            version = 1
            mode = 'offline'
            header = [ordered]@{
                preparedIndexSha256 = $prepared.sha256
                articles = $prepared.index.articleCount
                casesSha256 = Get-FileSha256 -Path $CasesPath
                questionSetSha256 = if ($questionReport) { $questionReport.questionSetSha256 } else { $null }
                catalogContext = 'technologies=al; other dimensions omitted (conditional rows retained)'
                ranker = 'Get-RankedArticles top 10 (CI fixture cutoff)'
            }
            totals = $totals
            domains = @($rows.Values)
            questions = $questionReport
            misses = @($misses | Sort-Object { $_.source }, { $_.id }, { $_.expected })
        }
        $OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
        Write-Reports -Report $report -Directory $OutputDirectory
        Write-Host "Offline discovery baseline: selected in-catalog $($totals.selected.inCatalog)/$($totals.selected.expected), ranker top-10 $($totals.selected.rankedTop10)/$($totals.selected.expected); paired in-catalog $($totals.paired.inCatalog)/$($totals.paired.expected), ranker top-10 $($totals.paired.rankedTop10)/$($totals.paired.expected). Report: $OutputDirectory" -ForegroundColor Green
        return
    }
    finally {
        if ($temporary) {
            Remove-Item -LiteralPath $temporary -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

# ---------------------------------------------------------------------------
# Run mode
# ---------------------------------------------------------------------------
$RunDirectory = (Resolve-Path -LiteralPath $RunDirectory).Path
if (-not $OutputDirectory) {
    $OutputDirectory = $RunDirectory
}
$run = Read-JsonFile -Path (Join-Path $RunDirectory 'run.json') -Label 'run.json'
if ($run.version -ne 1) {
    throw 'run.json version must be 1.'
}
foreach ($name in 'runId', 'bcqualityRoot', 'requested') {
    if (-not (Test-HasProperty $run $name) -or $null -eq $run.$name -or ($run.$name -is [string] -and -not $run.$name)) {
        throw "run.json requires '$name'."
    }
}
$bcqualityRoot = (Resolve-Path -LiteralPath ([string]$run.bcqualityRoot)).Path
$indexFile = Join-Path $RunDirectory 'knowledge-index.json'
$prepared = Read-Index -Path $indexFile
$schemaPath = Join-Path $PSScriptRoot '../schemas/discovery-trace.schema.json'
$cases = @(if ($CasesPath) { Read-Cases -Path $CasesPath })
$caseByModelId = @{}
foreach ($case in $cases) { $caseByModelId[[string]$case.modelId] = $case }
$questions = @(if (Test-Path -LiteralPath $QuestionsPath -PathType Leaf) { Read-QuestionSet -Path $QuestionsPath -IndexByPath $prepared.byPath })
$questionById = @{}
foreach ($question in $questions) { $questionById[[string]$question.id] = $question }

$invocationRoot = Join-Path $RunDirectory 'invocations'
$invocationDirectories = @(
    if (Test-Path -LiteralPath $invocationRoot -PathType Container) {
        Get-ChildItem -LiteralPath $invocationRoot -Directory | Sort-Object Name
    }
)
if (-not $invocationDirectories.Count) {
    throw "No invocation directories under $invocationRoot."
}

$domainRows = [ordered]@{}
$questionRows = [ordered]@{}
$misses = [Collections.Generic.List[object]]::new()
$excluded = [Collections.Generic.List[object]]::new()
$questionItems = [Collections.Generic.List[object]]::new()
$seenIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$cost = [ordered]@{
    invocations = 0
    domainsCalls = 0
    catalogCalls = 0
    articleCalls = 0
    sampleCalls = 0
    failedCalls = 0
    nativeReads = 0
    catalogBytes = [long]0
    bodyBytes = [long]0
    estimatedHelperTokens = [long]0
    host = [ordered]@{
        inputTokens = $null; outputTokens = $null; aiCredits = $null
        modelCalls = $null; toolCalls = $null; selfValidationCalls = $null; wallSeconds = $null
        invocationsWithEvidence = 0
    }
}
$observedModels = [Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)

foreach ($directory in $invocationDirectories) {
    $invocation = Read-JsonFile -Path (Join-Path $directory.FullName 'invocation.json') -Label 'invocation.json'
    $kind = [string]$invocation.kind
    $id = [string]$invocation.id
    if ($kind -cnotin 'review', 'question') {
        throw "$($directory.Name): kind must be review or question."
    }
    $repeat = if (Test-HasProperty $invocation 'repeat') { [int]$invocation.repeat } else { 1 }
    if ($repeat -lt 1) {
        throw "$($directory.Name): repeat must be a positive integer."
    }
    if (-not $seenIds.Add("$kind`n$id`n$repeat")) {
        throw "$($directory.Name): duplicate invocation for $kind '$id' (repeat $repeat)."
    }
    $case = $null
    $question = $null
    if ($kind -ceq 'review') {
        if (-not $caseByModelId.ContainsKey($id)) { throw "$($directory.Name): unknown review case '$id' (pass -CasesPath)." }
        $case = $caseByModelId[$id]
    }
    else {
        if (-not $questionById.ContainsKey($id)) { throw "$($directory.Name): unknown question '$id'." }
        $question = $questionById[$id]
    }

    $trace = Read-DiscoveryTrace -Path (Join-Path $directory.FullName 'trace.jsonl') -SchemaPath $schemaPath
    $cost.invocations++
    $cost.domainsCalls += $trace.domainsCalls
    $cost.catalogCalls += $trace.catalogCalls
    $cost.failedCalls += $trace.failedCalls
    $cost.nativeReads += $trace.nativeReads
    $cost.articleCalls += $trace.articleCalls
    $cost.sampleCalls += $trace.sampleCalls
    $cost.catalogBytes += $trace.catalogBytes
    $cost.bodyBytes += $trace.bodyBytes
    if (Test-HasProperty $invocation 'usage') {
        $usage = $invocation.usage
        $cost.host.invocationsWithEvidence++
        foreach ($name in 'inputTokens', 'outputTokens', 'aiCredits', 'modelCalls', 'toolCalls', 'selfValidationCalls', 'wallSeconds') {
            if ((Test-HasProperty $usage $name) -and $null -ne $usage.$name) {
                $cost.host[$name] = [double]($cost.host[$name] ?? 0) + [double]$usage.$name
            }
        }
        if ((Test-HasProperty $usage 'model') -and $usage.model) {
            $observedModels.Add([string]$usage.model) | Out-Null
        }
    }

    $status = 'valid'
    $reason = ''
    if ((Test-HasProperty $invocation 'contaminated') -and $invocation.contaminated) {
        $status = 'contaminated'
        $reason = if (Test-HasProperty $invocation 'contaminationReason') { [string]$invocation.contaminationReason } else { 'flagged by host audit' }
    }
    elseif (-not $trace.valid) {
        $status = 'invalid'
        $reason = $trace.problem
    }
    elseif ($trace.indexSha256.Count -and -not $trace.indexSha256.Contains($prepared.sha256)) {
        $status = 'invalid'
        $reason = 'trace used a different prepared index than the run'
    }
    $responsePath = Join-Path $directory.FullName 'response.json'
    $cited = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $outcome = $null
    if ($status -ceq 'valid' -and -not (Test-Path -LiteralPath $responsePath -PathType Leaf)) {
        $status = 'invalid'
        $reason = 'response.json missing'
    }
    if ($status -ceq 'valid') {
        $deliveredPaths = [string[]]@($trace.delivered.Keys)
        if ($kind -ceq 'review') {
            $sourceRoot = if (Test-HasProperty $invocation 'sourceRoot') { [string]$invocation.sourceRoot } else { [string]$run.sourceRoot }
            try {
                $accepted = & (Join-Path $PSScriptRoot 'Validate-FindingsReport.ps1') -ReportPath $responsePath `
                    -BCQualityRoot $bcqualityRoot -SourceRoot $sourceRoot `
                    -SourcePaths ([string[]]@($invocation.sourcePaths)) -RetrievedArticlePaths $deliveredPaths
                $cited = Get-CitedPaths -Report $accepted.report
                $outcome = [string]$accepted.report.outcome
            }
            catch {
                $status = 'invalid'
                $reason = $_.Exception.Message
            }
        }
        else {
            $work = Join-Path ([IO.Path]::GetTempPath()) ("bcquality_discovery_" + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $work | Out-Null
            try {
                $questionFile = Join-Path $work 'question.txt'
                $questionBytes = [Text.UTF8Encoding]::new($false).GetBytes([string]$question.question)
                [IO.File]::WriteAllBytes($questionFile, $questionBytes)
                $evidenceFile = Join-Path $work 'reads.json'
                [ordered]@{
                    runId = [string]$run.runId
                    questionSha256 = Get-Sha256Hex -Bytes $questionBytes
                    reads = @($trace.delivered.Values | ForEach-Object {
                        [ordered]@{ path = $_.path; complete = $true; bytes = $_.bytes; sha256 = $_.sha256 }
                    })
                } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $evidenceFile -Encoding utf8NoBOM
                $python = Get-Command python, python3 -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
                if (-not $python) {
                    throw 'Python is required to validate knowledge responses (tools/validate_knowledge_response.py).'
                }
                $output = & $python.Source (Join-Path $PSScriptRoot 'validate_knowledge_response.py') $responsePath `
                    --root $bcqualityRoot --question-file $questionFile --read-evidence $evidenceFile `
                    --run-id ([string]$run.runId) 2>&1
                if ($LASTEXITCODE -ne 0) {
                    $status = 'invalid'
                    $reason = "knowledge-response validation exit $LASTEXITCODE`: $((@($output) -join ' ').Trim())"
                }
                else {
                    $response = Read-JsonFile -Path $responsePath -Label 'response.json'
                    $cited = Get-CitedPaths -Report $response
                    $outcome = [string]$response.outcome
                }
            }
            finally {
                Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
    if ($status -cne 'valid') {
        $excluded.Add([ordered]@{ invocation = $directory.Name; kind = $kind; id = $id; status = $status; reason = $reason })
        continue
    }

    if ($kind -ceq 'review') {
        $domain = [string]$case.domain
        if (-not $domainRows.Contains($domain)) { $domainRows[$domain] = New-DomainRow -Domain $domain }
        $row = $domainRows[$domain]
        $expected = @($case.expected | ForEach-Object { [string]$_ })
        if (-not $expected.Count) {
            $row.cleanControls++
            if ($cited.Count) { $row.cleanControlsWithCitations++ }
            continue
        }
        $row.positives++
        $row.unexpectedCitations += @($cited | Where-Object { $expected -cnotcontains $_ }).Count
        foreach ($path in $expected) {
            $row.expected++
            if ($trace.surfaced.Contains($path)) { $row.inCatalog++ }
            if ($trace.requested.Contains($path)) { $row.requested++ }
            if ($trace.delivered.ContainsKey($path)) { $row.delivered++ }
            $class, $why = Get-MissClass -Path $path -IndexByPath $prepared.byPath -Trace $trace -Cited $cited
            $row.classes[$class]++
            if ($class -ceq 'cited') { $row.cited++ }
            else {
                $misses.Add([ordered]@{ source = 'fixture'; id = [string]$case.id; invocation = $directory.Name; repeat = $repeat; expected = $path; class = $class; reason = $why })
            }
        }
    }
    else {
        $qkind = [string]$question.kind
        if (-not $questionRows.Contains($qkind)) {
            $questionRows[$qkind] = [ordered]@{
                kind = $qkind; questions = 0; expected = 0; inCatalog = 0; delivered = 0; cited = 0
                discoveryRate = $null; falseCitations = 0; domainsSearched = 0; domainsSearchedAverage = $null
                classes = [ordered]@{}
            }
            foreach ($name in $classOrder) { $questionRows[$qkind].classes[$name] = 0 }
        }
        $row = $questionRows[$qkind]
        $row.questions++
        $row.domainsSearched += $trace.searchedDomains.Count
        $expected = @(if (Test-HasProperty $question 'expected') { $question.expected })
        $acceptable = @(if (Test-HasProperty $question 'acceptable') { $question.acceptable })
        $falseCited = @($cited | Where-Object { $expected -cnotcontains $_ -and $acceptable -cnotcontains $_ })
        $row.falseCitations += $falseCited.Count
        $itemClasses = [ordered]@{}
        foreach ($path in $expected) {
            $row.expected++
            if ($trace.surfaced.Contains($path)) { $row.inCatalog++ }
            if ($trace.delivered.ContainsKey($path)) { $row.delivered++ }
            $class, $why = Get-MissClass -Path $path -IndexByPath $prepared.byPath -Trace $trace -Cited $cited
            $row.classes[$class]++
            $itemClasses[$path] = $class
            if ($class -ceq 'cited') { $row.cited++ }
            else {
                $misses.Add([ordered]@{ source = 'question'; id = [string]$question.id; invocation = $directory.Name; repeat = $repeat; expected = $path; class = $class; reason = $why })
            }
        }
        $questionItems.Add([ordered]@{
            id = [string]$question.id
            repeat = $repeat
            kind = $qkind
            outcome = $outcome
            domainsSearched = @($trace.searchedDomains | Sort-Object)
            classes = $itemClasses
            falseCitations = @($falseCited | Sort-Object)
            overlap = Get-QuestionOverlap -Question $question -IndexByPath $prepared.byPath
        })
    }
}

$fixtureTotal = New-DomainRow -Domain '**Total**'
foreach ($row in $domainRows.Values) {
    foreach ($name in 'positives', 'expected', 'inCatalog', 'requested', 'delivered', 'cited', 'cleanControls', 'cleanControlsWithCitations', 'unexpectedCitations') {
        $fixtureTotal[$name] += $row[$name]
    }
    foreach ($name in $classOrder) { $fixtureTotal.classes[$name] += $row.classes[$name] }
    $row.discoveryRate = if ($row.expected) { [Math]::Round($row.cited / $row.expected, 4) } else { $null }
}
$fixtureTotal.discoveryRate = if ($fixtureTotal.expected) { [Math]::Round($fixtureTotal.cited / $fixtureTotal.expected, 4) } else { $null }
foreach ($row in $questionRows.Values) {
    $row.discoveryRate = if ($row.expected) { [Math]::Round($row.cited / $row.expected, 4) } else { $null }
    $row.domainsSearchedAverage = if ($row.questions) { [Math]::Round($row.domainsSearched / $row.questions, 2) } else { $null }
}
$cost.estimatedHelperTokens = Get-EstimatedTokens -Bytes ($cost.catalogBytes + $cost.bodyBytes)
$invalidCauses = @(
    $excluded | Where-Object { $_.status -ceq 'invalid' } | ForEach-Object {
        # The validators list the most specific cause first; group on it with identifiers masked.
        $cause = ([string]$_.reason -replace '^(Invalid findings-report JSON or schema: The JSON is not valid with the schema: |Findings-report acceptance failed: )', '' -split '; ')[0]
        $cause = $cause -replace 'case-[0-9a-f]{8}', 'case-*' -replace '\[\d+\]', '[n]' -replace '/\d+/', '/n/'
        if ($cause.Length -gt 200) { $cause = $cause.Substring(0, 200) }
        $cause
    } | Group-Object -CaseSensitive | Sort-Object @{ Expression = 'Count'; Descending = $true }, Name |
        ForEach-Object { [ordered]@{ count = $_.Count; cause = $_.Name } }
)

$report = [ordered]@{
    version = 1
    mode = 'run'
    header = [ordered]@{
        runId = [string]$run.runId
        bcqualityCommit = if (Test-HasProperty $run 'bcqualityCommit') { [string]$run.bcqualityCommit } else { $null }
        preparedIndexSha256 = $prepared.sha256
        casesSha256 = if ($CasesPath) { Get-FileSha256 -Path $CasesPath } else { $null }
        questionSetSha256 = if ($questions.Count) { Get-FileSha256 -Path $QuestionsPath } else { $null }
        requested = $run.requested
        observed = if ((Test-HasProperty $run 'observed') -and $null -ne $run.observed) { $run.observed } elseif ($observedModels.Count) { [ordered]@{ models = @($observedModels) } } else { $null }
        aiCredits = if ((Test-HasProperty $run 'aiCredits') -and $null -ne $run.aiCredits) { $run.aiCredits } else { $cost.host.aiCredits }
        invocations = $cost.invocations
        excluded = $excluded.Count
    }
    totals = [ordered]@{ fixtures = $fixtureTotal }
    domains = @($domainRows.Keys | Sort-Object | ForEach-Object { $domainRows[$_] })
    questions = [ordered]@{
        byKind = @($questionRows.Keys | Sort-Object | ForEach-Object { $questionRows[$_] })
        items = @($questionItems | Sort-Object { $_.id })
    }
    cost = $cost
    excluded = @($excluded)
    invalidCauses = $invalidCauses
    misses = @($misses | Sort-Object { $_.source }, { $_.id }, { $_.expected })
}
Write-Reports -Report $report -Directory ([IO.Path]::GetFullPath($OutputDirectory))
Write-Host "Discovery run classified: $($cost.invocations) invocation(s), $($excluded.Count) excluded; fixtures cited $($fixtureTotal.cited)/$($fixtureTotal.expected). Report: $OutputDirectory" -ForegroundColor Green
