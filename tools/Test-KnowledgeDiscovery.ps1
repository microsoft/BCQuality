<#
.SYNOPSIS
    Regression checks for discovery classification and reporting.
.DESCRIPTION
    Builds a small synthetic run from real retrieval-helper traces and
    hand-written outputs, then checks that Measure-KnowledgeDiscovery.ps1
    assigns every miss class, excludes invalid and contaminated invocations,
    validates knowledge responses, and produces deterministic reports. It also
    checks the question set and the offline baseline. No model is invoked.
#>
#requires -Version 7.5
[CmdletBinding()]
param(
    [string] $Root = (Resolve-Path (Join-Path $PSScriptRoot '..'))
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath $Root).Path

$measure = Join-Path $Root 'tools/Measure-KnowledgeDiscovery.ps1'
$search = Join-Path $Root 'tools/Search-Knowledge.ps1'
$getArticles = Join-Path $Root 'tools/Get-KnowledgeArticles.ps1'
$questionsPath = Join-Path $Root 'evaluation/discovery/questions.json'

function Assert-True {
    param([bool] $Condition, [string] $Message)
    if (-not $Condition) { throw "Assertion failed: $Message" }
}

function Assert-Equal {
    param($Actual, $Expected, [string] $Message)
    if ($Actual -cne $Expected) { throw "Assertion failed: $Message. Expected '$Expected', got '$Actual'." }
}

function Assert-Throws {
    param([scriptblock] $Action, [string] $Pattern, [string] $Message)
    try { & $Action }
    catch {
        if ($_.Exception.Message -notmatch $Pattern) {
            throw "Assertion failed: $Message. Wrong error: $($_.Exception.Message)"
        }
        return
    }
    throw "Assertion failed: $Message. No error was thrown."
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("bcquality_discovery_test_" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$previousTrace = $env:BCQUALITY_DISCOVERY_TRACE
try {
    $casesPath = Join-Path $tmp 'cases.json'
    & (Join-Path $Root 'tools/Test-ReviewFixtures.ps1') -Root $Root -CasesPath $casesPath | Out-Null
    $casesDocument = Get-Content -LiteralPath $casesPath -Raw | ConvertFrom-Json
    $performance = @($casesDocument.cases | Where-Object domain -ceq 'performance')
    $positives = @($performance | Where-Object { @($_.expected).Count } | Sort-Object id)
    $clean = @($performance | Where-Object { -not @($_.expected).Count } | Sort-Object id)[0]
    Assert-True ($positives.Count -ge 11) 'performance has enough selected positives for the synthetic run'

    $run = Join-Path $tmp 'run'
    $sourceRoot = Join-Path $tmp 'source'
    New-Item -ItemType Directory -Path (Join-Path $run 'invocations'), $sourceRoot -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $sourceRoot 'case.al') -Value @('line one', 'line two', 'line three') -Encoding utf8NoBOM
    $indexPath = Join-Path $run 'knowledge-index.json'
    & (Join-Path $Root 'tools/Build-KnowledgeIndex.ps1') -BCQualityRoot $Root -IndexPath $indexPath | Out-Null
    [ordered]@{
        version = 1
        runId = 'discovery-test-run'
        bcqualityRoot = $Root
        bcqualityCommit = 'synthetic'
        sourceRoot = $sourceRoot
        requested = [ordered]@{ model = 'synthetic-model'; reasoningEffort = 'default' }
        observed = $null
        aiCredits = $null
    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $run 'run.json') -Encoding utf8NoBOM

    function Invoke-Catalog {
        param([hashtable] $Extra = @{}, [switch] $FirstPageOnly)
        $offset = 0
        $snapshot = ''
        do {
            $arguments = @{ BCQualityRoot = $Root; IndexPath = $indexPath; Domain = 'performance'; Technologies = @('al'); Offset = $offset }
            foreach ($key in $Extra.Keys) { $arguments[$key] = $Extra[$key] }
            if ($snapshot) { $arguments.Snapshot = $snapshot }
            $page = & $search @arguments | ConvertFrom-Json
            if ($FirstPageOnly) { return $page }
            if (-not $page.complete) {
                $offset = $page.continuation.offset
                $snapshot = $page.continuation.snapshot
            }
        } while (-not $page.complete)
        return $page
    }

    function New-Report {
        param([string[]] $Cited = @())
        $findings = @(
            foreach ($path in $Cited) {
                [ordered]@{
                    id = $path
                    severity = 'minor'
                    message = 'Synthetic finding.'
                    location = [ordered]@{ file = 'case.al'; line = 2 }
                    references = @([ordered]@{ path = $path })
                    confidence = 'high'
                    domain = 'Performance'
                }
            }
        )
        return [ordered]@{
            skill = [ordered]@{ id = 'al-performance-review'; version = 1 }
            outcome = 'completed'
            summary = [ordered]@{
                counts = [ordered]@{ blocker = 0; major = 0; minor = $findings.Count; info = 0 }
                coverage = [ordered]@{ 'worklist-size' = 1; 'items-evaluated' = 1 }
            }
            findings = $findings
            suppressed = @()
        }
    }

    $script:invocationNumber = 0
    function New-Invocation {
        param(
            [string] $Kind,
            [string] $Id,
            [scriptblock] $Retrieval,
            $Response,
            [hashtable] $Extra = @{}
        )
        $script:invocationNumber++
        $directory = Join-Path $run ("invocations/{0:d2}-{1}" -f $script:invocationNumber, $Id)
        New-Item -ItemType Directory -Path $directory | Out-Null
        $tracePath = Join-Path $directory 'trace.jsonl'
        if ($Retrieval) {
            $env:BCQUALITY_DISCOVERY_TRACE = $tracePath
            try { $null = & $Retrieval } finally { $env:BCQUALITY_DISCOVERY_TRACE = $previousTrace }
        }
        $invocation = [ordered]@{ kind = $Kind; id = $Id }
        if ($Kind -ceq 'review') { $invocation.sourcePaths = @('case.al') }
        foreach ($key in $Extra.Keys) { $invocation[$key] = $Extra[$key] }
        $invocation | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $directory 'invocation.json') -Encoding utf8NoBOM
        if ($null -ne $Response) {
            $Response | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath (Join-Path $directory 'response.json') -Encoding utf8NoBOM
        }
        return $tracePath
    }

    $e = @($positives | ForEach-Object { [string]$_.expected[0] })
    $m = @($positives | ForEach-Object { [string]$_.modelId })

    # 1 cited
    $null = New-Invocation review $m[0] { Invoke-Catalog; & $getArticles -BCQualityRoot $Root -IndexPath $indexPath -Paths @($e[0]) } (New-Report -Cited $e[0]) @{ usage = @{ model = 'synthetic-model'; inputTokens = 100; outputTokens = 10; aiCredits = 0.5 } }
    # 2 not selected
    $null = New-Invocation review $m[1] { Invoke-Catalog; & $getArticles -BCQualityRoot $Root -IndexPath $indexPath -Paths @($e[0]) } (New-Report)
    # 3 opened, not cited
    $null = New-Invocation review $m[2] { Invoke-Catalog; & $getArticles -BCQualityRoot $Root -IndexPath $indexPath -Paths @($e[2]) } (New-Report)
    # 4 not delivered: requested, abandoned before its body arrived
    $trace = New-Invocation review $m[3] { Invoke-Catalog; & $getArticles -BCQualityRoot $Root -IndexPath $indexPath -Paths @($e[3]) } (New-Report)
    $lines = [IO.File]::ReadAllLines($trace)
    $record = $lines[-1] | ConvertFrom-Json -AsHashtable
    $record.remaining = @($record.requested)
    $record.delivered = @()
    $record.complete = $false
    $lines[-1] = $record | ConvertTo-Json -Depth 8 -Compress
    [IO.File]::WriteAllText($trace, (($lines -join "`n") + "`n"))
    # 5 filtered by applicability
    $filtered = Invoke-Catalog -Extra @{ Technologies = @('javascript') }
    Assert-True (@($filtered.candidates | Where-Object path -ceq $e[4]).Count -eq 0) 'javascript context filters the AL article'
    $null = New-Invocation review $m[4] { Invoke-Catalog -Extra @{ Technologies = @('javascript') } } (New-Report)
    # 6 not surfaced: paging stopped early
    $firstPage = Invoke-Catalog -Extra @{ MaxBytes = 2048 } -FirstPageOnly
    $unpaged = @($positives | Select-Object -Skip 5 | Where-Object { @($firstPage.candidates.path) -cnotcontains [string]$_.expected[0] })[0]
    $null = New-Invocation review ([string]$unpaged.modelId) { Invoke-Catalog -Extra @{ MaxBytes = 2048 } -FirstPageOnly } (New-Report)
    $used = @($m[0..4]) + @([string]$unpaged.modelId)
    $rest = @($positives | Where-Object { $used -cnotcontains [string]$_.modelId })
    # 7 not surfaced: domain never searched (no trace file)
    $null = New-Invocation review ([string]$rest[0].modelId) $null (New-Report)
    # 8 not covered: expected article absent from the prepared index
    $missingPath = 'microsoft/knowledge/performance/not-in-the-prepared-index.md'
    $rest[1].expected = @($missingPath)
    $null = New-Invocation review ([string]$rest[1].modelId) { Invoke-Catalog } (New-Report)
    # 9 clean control with a citation
    $null = New-Invocation review ([string]$clean.modelId) { & $getArticles -BCQualityRoot $Root -IndexPath $indexPath -Paths @($e[0]) } (New-Report -Cited $e[0])
    # 10 invalid: cites an article whose body was never delivered
    $null = New-Invocation review ([string]$rest[2].modelId) { Invoke-Catalog } (New-Report -Cited ([string]$rest[2].expected[0]))
    # 11 contaminated
    $null = New-Invocation review ([string]$rest[3].modelId) { Invoke-Catalog } (New-Report) @{ contaminated = $true; contaminationReason = 'native read of a .bad.al sample' }
    # 12 missing response
    $null = New-Invocation review ([string]$rest[4].modelId) { Invoke-Catalog } $null
    # 13 request failed: the only call naming the expected article threw
    $failedExpected = [string]$rest[5].expected[0]
    $null = New-Invocation review ([string]$rest[5].modelId) {
        Invoke-Catalog
        try {
            & $getArticles -BCQualityRoot $Root -IndexPath $indexPath -Paths @($failedExpected, 'microsoft/knowledge/performance/typo-in-path.md')
        }
        catch { }
    } (New-Report)
    # 14 not surfaced after an unknown-domain search and a native index read
    $unknownTrace = New-Invocation review ([string]$rest[6].modelId) {
        & $search -BCQualityRoot $Root -IndexPath $indexPath -ListDomains -Technologies @('al')
        & $search -BCQualityRoot $Root -IndexPath $indexPath -Domain 'perf' -Technologies @('al') -WarningAction SilentlyContinue
    } (New-Report)
    Add-Content -LiteralPath $unknownTrace -Value '{"v":1,"tool":"native-read","path":"knowledge-index.json","via":"view","source":"host-log"}' -Encoding utf8NoBOM
    # 15 ambiguous: a complete search with the wrong context must not mask an incomplete search with the right one
    $ambiguous = @($rest | Select-Object -Skip 7 | Where-Object { @($firstPage.candidates.path) -cnotcontains [string]$_.expected[0] })[0]
    $null = New-Invocation review ([string]$ambiguous.modelId) {
        Invoke-Catalog -Extra @{ Technologies = @('javascript') }
        Invoke-Catalog -Extra @{ MaxBytes = 2048 } -FirstPageOnly
    } (New-Report)
    $casesDocument | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $casesPath -Encoding utf8NoBOM

    $questions = (Get-Content -LiteralPath $questionsPath -Raw | ConvertFrom-Json).questions
    $knowledgeQuestion = @($questions | Where-Object id -ceq 'perf-check-before-loop')[0]
    $knowledgePath = [string]$knowledgeQuestion.expected[0]
    $null = New-Invocation question 'perf-check-before-loop' { Invoke-Catalog; & $getArticles -BCQualityRoot $Root -IndexPath $indexPath -Paths @($knowledgePath) } ([ordered]@{
        skill = [ordered]@{ id = 'al-knowledge'; version = 1 }
        outcome = 'completed'
        question = [string]$knowledgeQuestion.question
        answer = 'Synthetic answer.'
        references = @([ordered]@{ path = $knowledgePath; applicability = 'applicable'; unknown = @() })
        suppressed = @()
    })
    $null = New-Invocation question 'perf-check-before-loop' { Invoke-Catalog; & $getArticles -BCQualityRoot $Root -IndexPath $indexPath -Paths @($knowledgePath) } ([ordered]@{
        skill = [ordered]@{ id = 'al-knowledge'; version = 1 }
        outcome = 'completed'
        question = [string]$knowledgeQuestion.question
        answer = 'Synthetic answer, second repeat.'
        references = @([ordered]@{ path = $knowledgePath; applicability = 'applicable'; unknown = @() })
        suppressed = @()
    }) @{ repeat = 2; usage = @{ toolCalls = 7; selfValidationCalls = 1; wallSeconds = 12.5 } }
    $gapCited = @($questions | Where-Object id -ceq 'gap-power-bi-model')[0]
    $null = New-Invocation question 'gap-power-bi-model' { & $getArticles -BCQualityRoot $Root -IndexPath $indexPath -Paths @($e[0]) } ([ordered]@{
        skill = [ordered]@{ id = 'al-knowledge'; version = 1 }
        outcome = 'completed'
        question = [string]$gapCited.question
        answer = 'Synthetic adjacent answer.'
        references = @([ordered]@{ path = $e[0]; applicability = 'applicable'; unknown = @() })
        suppressed = @()
    })
    $gapClean = @($questions | Where-Object id -ceq 'gap-sql-collation')[0]
    $null = New-Invocation question 'gap-sql-collation' $null ([ordered]@{
        skill = [ordered]@{ id = 'al-knowledge'; version = 1 }
        outcome = 'no-knowledge'
        question = [string]$gapClean.question
        answer = 'BCQuality has no guidance on this topic.'
        references = @()
        suppressed = @()
    })

    $outputA = Join-Path $tmp 'report-a'
    $outputB = Join-Path $tmp 'report-b'
    & $measure -Root $Root -CasesPath $casesPath -QuestionsPath $questionsPath -RunDirectory $run -OutputDirectory $outputA | Out-Null
    & $measure -Root $Root -CasesPath $casesPath -QuestionsPath $questionsPath -RunDirectory $run -OutputDirectory $outputB | Out-Null
    Assert-Equal (Get-Content -LiteralPath (Join-Path $outputA 'discovery-report.json') -Raw) `
        (Get-Content -LiteralPath (Join-Path $outputB 'discovery-report.json') -Raw) 'run report is deterministic'
    Assert-True (Test-Path -LiteralPath (Join-Path $outputA 'discovery-report.md') -PathType Leaf) 'markdown report is written'

    $report = Get-Content -LiteralPath (Join-Path $outputA 'discovery-report.json') -Raw | ConvertFrom-Json
    $row = @($report.domains | Where-Object domain -ceq 'performance')[0]
    Assert-Equal $row.positives 11 'valid positives counted'
    Assert-Equal $row.expected 11 'expected articles counted'
    Assert-Equal $row.cited 1 'cited count'
    Assert-Equal $row.classes.cited 1 'cited class'
    Assert-Equal $row.classes.'not-selected' 1 'not-selected class'
    Assert-Equal $row.classes.'opened-not-cited' 1 'opened-not-cited class'
    Assert-Equal $row.classes.'not-delivered' 1 'not-delivered class'
    Assert-Equal $row.classes.'filtered-by-applicability' 1 'filtered-by-applicability class'
    Assert-Equal $row.classes.'not-surfaced' 4 'not-surfaced class'
    Assert-Equal $row.classes.'request-failed' 1 'request-failed class'
    Assert-Equal $row.classes.'not-covered' 1 'not-covered class'
    Assert-Equal $row.cleanControls 1 'clean controls counted'
    Assert-Equal $row.cleanControlsWithCitations 1 'clean control citation counted'
    Assert-Equal $row.discoveryRate 0.0909 'discovery rate'
    $reasons = @($report.misses | Where-Object class -ceq 'not-surfaced' | ForEach-Object reason | Sort-Object)
    Assert-Equal ($reasons -join '|') 'catalog paging incomplete|catalog paging incomplete; ambiguous: a complete request (technologies=javascript) also omitted it|domain not searched|domain not searched; unknown-domain-searched: perf; index-read-natively' 'not-surfaced reasons are distinguished'
    $filteredMiss = @($report.misses | Where-Object class -ceq 'filtered-by-applicability')[0]
    Assert-Equal $filteredMiss.reason 'applicability (technologies=javascript)' 'filter reason names the request context'
    $ambiguousMiss = @($report.misses | Where-Object id -ceq ([string]$ambiguous.id))[0]
    Assert-Equal $ambiguousMiss.class 'not-surfaced' 'complete wrong-context search does not mask incomplete paging'
    Assert-True ($filteredMiss.invocation -like '05-*' -and $filteredMiss.repeat -eq 1) 'miss rows carry invocation and repeat'
    Assert-True ((Get-Content -LiteralPath (Join-Path $outputA 'discovery-report.md') -Raw) -match '\| Source \| Case \| Invocation \| Repeat \|') 'markdown misses show invocation and repeat'
    Assert-Equal @($report.excluded).Count 3 'invalid and contaminated invocations are excluded'
    Assert-Equal @($report.excluded | Where-Object status -ceq 'contaminated').Count 1 'contamination is reported'
    Assert-True (@($report.excluded | Where-Object { $_.reason -match 'Findings-report acceptance failed' }).Count -eq 1) 'citation without delivered body fails acceptance'
    Assert-True (@($report.excluded | Where-Object reason -ceq 'response.json missing').Count -eq 1) 'missing response is invalid'

    $design = @($report.questions.byKind | Where-Object kind -ceq 'knowledge')[0]
    Assert-Equal $design.cited 2 'knowledge question citations validated and counted per repeat'
    Assert-Equal (@($report.questions.items | Where-Object { $_.id -ceq 'perf-check-before-loop' } | ForEach-Object repeat | Sort-Object) -join ',') '1,2' 'question repeats are reported separately'
    $gap = @($report.questions.byKind | Where-Object kind -ceq 'gap')[0]
    Assert-Equal $gap.questions 2 'gap questions counted'
    Assert-Equal $gap.falseCitations 1 'gap citation counted as false'
    Assert-Equal $report.cost.invocations 19 'every invocation contributes cost'
    Assert-True ($report.cost.failedCalls -ge 1 -and $report.cost.domainsCalls -eq 1 -and $report.cost.nativeReads -eq 1) 'failed calls, domain-list calls and native reads are counted'
    Assert-Equal $report.cost.host.toolCalls 7 'host tool calls come from host evidence'
    Assert-Equal $report.cost.host.selfValidationCalls 1 'self-validation calls come from host evidence'
    Assert-True (@($report.invalidCauses).Count -ge 1 -and @($report.invalidCauses)[0].count -ge 1) 'invalid outputs are grouped by cause'
    Assert-True ($report.cost.catalogCalls -gt 0 -and $report.cost.bodyBytes -gt 0) 'helper calls and bytes are measured'
    Assert-Equal $report.cost.estimatedHelperTokens ([long][Math]::Ceiling(($report.cost.catalogBytes + $report.cost.bodyBytes) / 4.0)) 'token estimate is bytes / 4'
    Assert-Equal $report.cost.host.aiCredits 0.5 'host credits come only from host evidence'
    Assert-Equal $report.header.requested.model 'synthetic-model' 'requested model is recorded'
    Assert-Equal ($report.header.observed.models -join ',') 'synthetic-model' 'observed model comes from host evidence'

    # Tampered trace invalidates only that invocation.
    $tampered = Get-ChildItem -LiteralPath (Join-Path $run 'invocations') -Directory | Sort-Object Name | Select-Object -First 1
    Add-Content -LiteralPath (Join-Path $tampered.FullName 'trace.jsonl') -Value '{"v":1,"tool":"catalog"}' -Encoding utf8NoBOM
    $outputC = Join-Path $tmp 'report-c'
    & $measure -Root $Root -CasesPath $casesPath -QuestionsPath $questionsPath -RunDirectory $run -OutputDirectory $outputC | Out-Null
    $tamperedReport = Get-Content -LiteralPath (Join-Path $outputC 'discovery-report.json') -Raw | ConvertFrom-Json
    Assert-True (@($tamperedReport.excluded | Where-Object { $_.reason -match 'discovery-trace schema' }).Count -eq 1) 'schema-invalid trace is excluded'

    # Question-set validation rejects malformed ground truth.
    $badQuestions = Join-Path $tmp 'bad-questions.json'
    [ordered]@{ version = 1; questions = @(
        [ordered]@{ id = 'gap-with-answer'; kind = 'gap'; question = 'Q?'; expected = @($e[0]) }
    ) } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $badQuestions -Encoding utf8NoBOM
    Assert-Throws {
        & $measure -Root $Root -CasesPath $casesPath -QuestionsPath $badQuestions -RunDirectory $run -OutputDirectory (Join-Path $tmp 'bad')
    } 'gap questions must not list expected' 'gap question with expected articles is rejected'
    [ordered]@{ version = 1; questions = @(
        [ordered]@{ id = 'unknown-path'; kind = 'knowledge'; question = 'Q?'; expected = @($missingPath) }
    ) } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $badQuestions -Encoding utf8NoBOM
    Assert-Throws {
        & $measure -Root $Root -CasesPath $casesPath -QuestionsPath $badQuestions -RunDirectory $run -OutputDirectory (Join-Path $tmp 'bad')
    } 'not in the prepared index' 'question citing an unindexed article is rejected'

    # Offline baseline over the committed corpus and question set.
    & (Join-Path $Root 'tools/Test-ReviewFixtures.ps1') -Root $Root -CasesPath $casesPath | Out-Null
    $offline = Join-Path $tmp 'offline'
    & $measure -Root $Root -Offline -CasesPath $casesPath -QuestionsPath $questionsPath -IndexPath $indexPath -OutputDirectory $offline | Out-Null
    $offlineReport = Get-Content -LiteralPath (Join-Path $offline 'discovery-report.json') -Raw | ConvertFrom-Json
    $selectedPositives = @($casesDocument.cases | Where-Object { @($_.expected).Count }).Count
    Assert-Equal $offlineReport.totals.selected.expected $selectedPositives 'offline covers every selected positive'
    Assert-Equal $offlineReport.totals.selected.rankedTop10 $selectedPositives 'selected fixtures pass the CI ranker cutoff'
    Assert-True ($offlineReport.totals.paired.expected -ge $selectedPositives) 'offline covers every paired article'
    Assert-Equal @($offlineReport.questions.items).Count @($questions).Count 'offline covers every question'
    Assert-Equal @($offlineReport.questions.items | Where-Object { $_.inCatalog -ne $_.expected }).Count 0 'every expected question article is reachable'

    Write-Host "Knowledge discovery check PASSED: every miss class, exclusions, question validation and offline baseline verified." -ForegroundColor Green
}
finally {
    $env:BCQUALITY_DISCOVERY_TRACE = $previousTrace
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
