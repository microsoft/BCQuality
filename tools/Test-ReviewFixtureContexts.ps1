<#
.SYNOPSIS
    Regression checks for context-dependent review fixtures after neutral preparation.
#>
[CmdletBinding()]
param(
    [string] $Root = (Resolve-Path (Join-Path $PSScriptRoot '..')),
    [string] $WorkDirectory = (Join-Path ([IO.Path]::GetTempPath()) "bcquality-context-tests-$([guid]::NewGuid().ToString('N'))")
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath $Root).Path
New-Item -ItemType Directory -Path $WorkDirectory -ErrorAction Stop | Out-Null
$runner = (Get-Process -Id $PID).Path
$harness = Join-Path $Root 'tools/Test-ReviewFixtures.ps1'
$manifestReader = Join-Path $Root 'tools/Read-ReviewFixtureManifest.ps1'
$prepared = Join-Path $WorkDirectory 'prepared'
$log = @(& $runner -NoProfile -File $harness -Root $Root -PrepareDirectory $prepared 2>&1)
if ($LASTEXITCODE -ne 0) { throw "Fixture preparation failed: $($log -join [Environment]::NewLine)" }

function Assert-True {
    param([bool] $Condition, [string] $Message)
    if (-not $Condition) { throw $Message }
}

function Get-OpaqueId {
    param([string] $ManifestId)
    $hash = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($ManifestId))
    return 'case-' + [Convert]::ToHexString($hash).Substring(0, 8).ToLowerInvariant()
}

$slug = 'describe-api-pages-for-mcp-with-abouttext'
$prefix = "web-services-$slug"
$mcpContext = "Target Business Central online version 28. The API page and API query in this input are exposed as tools through Business Central's built-in MCP server."
$restContext = 'Target Business Central online version 28. The API page and API query in this input serve a REST integration only and are not exposed through MCP.'
$ids = @{
    bad = Get-OpaqueId "$prefix-bad"
    good = Get-OpaqueId "$prefix-good"
    rest = Get-OpaqueId "$prefix-clean-non-mcp"
}
$all = Get-Content -LiteralPath (Join-Path $prepared 'review-request.json') -Raw | ConvertFrom-Json
$domain = Get-Content -LiteralPath (Join-Path $prepared 'request-web-services.json') -Raw | ConvertFrom-Json
foreach ($kind in 'bad', 'good', 'rest') {
    $id = $ids[$kind]
    $expectedContext = if ($kind -eq 'rest') { $restContext } else { $mcpContext }
    $singlePath = Join-Path $prepared "request-$id.json"
    Assert-True (Test-Path -LiteralPath $singlePath) "Missing prepared context case: $kind"
    $single = Get-Content -LiteralPath $singlePath -Raw | ConvertFrom-Json
    foreach ($request in $all, $domain, $single) {
        $case = @($request.cases | Where-Object id -eq $id)
        Assert-True ($case.Count -eq 1) "Context case $kind must occur once in each request format."
        Assert-True ($case[0].PSObject.Properties.Name -contains 'context') "Prepared $kind case lost its deployment context."
        Assert-True ($case[0].context -ceq $expectedContext) "Prepared $kind case has the wrong context."
        $keys = @($case[0].PSObject.Properties.Name | Sort-Object) -join ','
        Assert-True ($keys -ceq 'context,file,id') "Prepared $kind case reveals internal fixture metadata."
    }
}
$badCode = Get-Content -LiteralPath (Join-Path $prepared "$($ids.bad).al") -Raw
$restCode = Get-Content -LiteralPath (Join-Path $prepared "$($ids.rest).al") -Raw
Assert-True ($badCode -ceq $restCode) 'The non-MCP control must use exactly the positive case code; only deployment context changes.'
Assert-True ($badCode -notmatch '(?m)^\s*//') 'Full-line comments must still be removed.'
$fixtureManifest = & $manifestReader -Root $Root
$externalEventSlug = 'raise-external-business-events-for-power-automate'
$externalEventContext = $fixtureManifest.overrides.'web-services'.articleOverrides.$externalEventSlug.context
Assert-True (-not [string]::IsNullOrWhiteSpace($externalEventContext)) 'Missing external-event deployment context.'
$externalEventIds = @('bad', 'good' | ForEach-Object { Get-OpaqueId "web-services-$externalEventSlug-$_" })
foreach ($id in $externalEventIds) {
    $single = Get-Content -LiteralPath (Join-Path $prepared "request-$id.json") -Raw | ConvertFrom-Json
    foreach ($request in $all, $domain, $single) {
        $case = @($request.cases | Where-Object id -eq $id)
        Assert-True ($case.Count -eq 1) "External-event case $id must occur once in each request format."
        Assert-True ($case[0].context -ceq $externalEventContext) "External-event case $id lost its own deployment context."
    }
}
foreach ($case in @($domain.cases | Where-Object { $_.id -notin @($ids.Values) })) {
    if ($case.id -notin $externalEventIds) {
        Assert-True ($case.PSObject.Properties.Name -notcontains 'context') "Unexpected context on web-services case $($case.id)."
    }
}
$finance = Get-Content -LiteralPath (Join-Path $prepared 'request-finance.json') -Raw | ConvertFrom-Json
foreach ($case in $finance.cases) {
    Assert-True ($case.context -ceq 'Target Business Central 28, worldwide standard application (w1). Review each file as an independent source input.') 'Existing domain-wide context changed.'
}

$licenseSlug = 'triage-posted-table-license-failures-against-baseline'
$licenseContext = $fixtureManifest.overrides.testing.articleOverrides.$licenseSlug.context
$testing = Get-Content -LiteralPath (Join-Path $prepared 'request-testing.json') -Raw | ConvertFrom-Json
$licenseIds = @('bad', 'good' | ForEach-Object { Get-OpaqueId "testing-$licenseSlug-$_" })
foreach ($id in $licenseIds) {
    $single = Get-Content -LiteralPath (Join-Path $prepared "request-$id.json") -Raw | ConvertFrom-Json
    foreach ($request in $all, $testing, $single) {
        $case = @($request.cases | Where-Object id -eq $id)
        Assert-True ($case.Count -eq 1) 'The posted-table license case must occur once in each request format.'
        Assert-True ($case[0].context -ceq $licenseContext) 'The posted-table license case lost its deployment context.'
        $keys = @($case[0].PSObject.Properties.Name | Sort-Object) -join ','
        Assert-True ($keys -ceq 'context,file,id') 'The posted-table license case reveals internal fixture metadata.'
    }
}
$permissionSlug = 'permission-tests-must-lower-the-execution-context'
$permissionContext = $fixtureManifest.overrides.testing.articleOverrides.$permissionSlug.context
$permissionIds = @('bad', 'good' | ForEach-Object { Get-OpaqueId "testing-$permissionSlug-$_" })
foreach ($id in $permissionIds) {
    $case = @($testing.cases | Where-Object id -eq $id)
    Assert-True ($case.Count -eq 1) 'The permission-set coverage case must occur once in the testing request.'
    Assert-True ($case[0].context -ceq $permissionContext) 'The permission-set coverage case lost its test-app context.'
}
foreach ($case in @($testing.cases | Where-Object { $_.id -notin $licenseIds -and $_.id -notin $permissionIds })) {
    Assert-True ($case.PSObject.Properties.Name -notcontains 'context') 'Article-specific context leaked to another testing article.'
}

$performance = Get-Content -LiteralPath (Join-Path $prepared 'request-performance.json') -Raw | ConvertFrom-Json
$performanceContextIds = @()
foreach ($performanceSlug in 'dataaccessintent-readonly-on-analytical-objects', 'prefer-related-table-over-extension-on-hot-ledgers') {
    $context = $fixtureManifest.overrides.performance.articleOverrides.$performanceSlug.context
    Assert-True (-not [string]::IsNullOrWhiteSpace($context)) "Missing performance deployment context: $performanceSlug"
    foreach ($kind in 'bad', 'good') {
        $id = Get-OpaqueId "performance-$performanceSlug-$kind"
        $performanceContextIds += $id
        $single = Get-Content -LiteralPath (Join-Path $prepared "request-$id.json") -Raw | ConvertFrom-Json
        foreach ($request in $all, $performance, $single) {
            $case = @($request.cases | Where-Object id -eq $id)
            Assert-True ($case.Count -eq 1) "Performance case $performanceSlug/$kind must occur once in each request format."
            Assert-True ($case[0].context -ceq $context) "Performance case $performanceSlug/$kind lost its deployment context."
            $keys = @($case[0].PSObject.Properties.Name | Sort-Object) -join ','
            Assert-True ($keys -ceq 'context,file,id') "Performance case $performanceSlug/$kind reveals internal fixture metadata."
        }
        $articlePath = "microsoft/knowledge/performance/$performanceSlug.md"
        Assert-True ($articlePath -cin @($single.candidateArticles.path)) "Performance case $performanceSlug/$kind lost its primary candidate."
    }
}
foreach ($case in @($performance.cases | Where-Object id -notin $performanceContextIds)) {
    Assert-True ($case.PSObject.Properties.Name -notcontains 'context') 'Article-specific context leaked to another performance article.'
}

# Exercise scoring through the public CLI. Other positive cases intentionally
# have no findings; only the context control's specific diagnostics are asserted.
$results = [pscustomobject]@{ cases = @($all.cases | ForEach-Object { [pscustomobject]@{ id = $_.id; findings = @() } }) }
$resultsPath = Join-Path $WorkDirectory 'results.json'
$results | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $resultsPath -Encoding utf8
$score = @(& $runner -NoProfile -File $harness -Root $Root -ResultsPath $resultsPath 2>&1) -join "`n"
Assert-True ($LASTEXITCODE -eq 1) 'Empty findings must fail the positive cases.'
Assert-True (-not $score.Contains("${prefix}-clean-non-mcp:")) 'An empty non-MCP control should be accepted.'
($results.cases | Where-Object id -eq $ids.rest).findings = @('microsoft/knowledge/web-services/describe-api-pages-for-mcp-with-abouttext.md')
$results | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $resultsPath -Encoding utf8
$score = @(& $runner -NoProfile -File $harness -Root $Root -ResultsPath $resultsPath 2>&1) -join "`n"
Assert-True ($LASTEXITCODE -eq 1 -and $score.Contains("${prefix}-clean-non-mcp: clean control produced finding(s):")) 'Scoring must reject a finding on the non-MCP control.'
$results.cases = @($results.cases | Where-Object id -ne $ids.rest)
$results | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $resultsPath -Encoding utf8
$score = @(& $runner -NoProfile -File $harness -Root $Root -ResultsPath $resultsPath 2>&1) -join "`n"
Assert-True ($LASTEXITCODE -eq 1 -and $score.Contains("Results missing case: ${prefix}-clean-non-mcp")) 'Scoring must require the non-MCP control.'

foreach ($invalid in 'unselected-article', 'empty-context', 'empty-clean-context', 'invalid-control-name') {
    $manifest = & $manifestReader -Root $Root
    $entry = $manifest.overrides.'web-services'.articleOverrides.$slug
    switch ($invalid) {
        'unselected-article' { $manifest.overrides.'web-services'.articleOverrides | Add-Member -NotePropertyName 'not-selected' -NotePropertyValue $entry }
        'empty-context' { $entry.context = ' ' }
        'empty-clean-context' { $entry.cleanContexts.'non-mcp' = ' ' }
        'invalid-control-name' { $entry.cleanContexts | Add-Member -NotePropertyName '../escape' -NotePropertyValue $restContext }
    }
    $manifestPath = Join-Path $WorkDirectory "$invalid.json"
    $manifest | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $manifestPath -Encoding utf8
    $validation = @(& $runner -NoProfile -File $harness -Root $Root -ManifestPath $manifestPath 2>&1) -join "`n"
    Assert-True ($LASTEXITCODE -eq 1 -and $validation.Contains('articleOverrides')) "Invalid article override was not diagnosed: $invalid"
}
# BDD tag lines: exact standalone tags survive preparation; everything else is
# stripped exactly as before.
. (Join-Path $Root 'tools/Review-FixtureText.ps1')
function ConvertTo-PreviousFixtureText {
    param([string] $Text)
    $previous = [regex]::Replace($Text, '(?m)^\s*//.*(?:\r?\n|$)', '')
    return [regex]::Replace($previous, '\b(?:Good|Bad)\b', 'Eval')
}
foreach ($newline in "`n", "`r`n") {
    $kept = @(
        '// [FEATURE] Sales pricing',
        '        // [SCENARIO] A customer price applies to the order line',
        "`t// [GIVEN] a customer",
        '    //[WHEN] the line is created',
        '    //   [THEN] the unit price is taken from the price list',
        "    // [THEN]`tthe line amount is recalculated",
        '    // [THEN]'
    )
    $stripped = @(
        '    // [Given] a customer', '    // [given] a customer', '    // [WHENEVER] the line is created',
        '    // [WHEN]: the line is created', '    // [WHEN]the line is created', '    // [WHEN]-the line is created',
        '    /// [WHEN] the line is created', '    // [ WHEN ] the line is created', '    // - [WHEN] the line is created',
        '    // Note: [WHEN] the line is created', '    // // [WHEN] the line is created', '    // [STEP] the line is created',
        '    // Ordinary comment'
    )
    foreach ($line in $kept) {
        $text = "begin$newline$line${newline}end;$newline"
        Assert-True ((ConvertTo-ReviewFixtureText -Text $text) -ceq $text) "Exact BDD tag line was not kept: '$line'"
        Assert-True (@(Get-BddTagLine -Text $text).Count -eq 1) "Exact BDD tag line was not recognized: '$line'"
    }
    foreach ($line in $stripped) {
        $text = "begin$newline$line${newline}end;$newline"
        Assert-True ((ConvertTo-ReviewFixtureText -Text $text) -ceq "begin${newline}end;$newline") "Near-miss tag or ordinary comment was not stripped: '$line'"
        Assert-True (@(Get-BddTagLine -Text $text).Count -eq 0) "Near-miss tag was recognized as a BDD tag: '$line'"
    }
    $inline = "    Customer.Insert(); // [WHEN] inline after code$newline"
    Assert-True ((ConvertTo-ReviewFixtureText -Text $inline) -ceq $inline) 'Inline comments after code must stay unchanged.'
    Assert-True (@(Get-BddTagLine -Text $inline).Count -eq 0) 'A tag after code is not a standalone tag line.'
    $untagged = "codeunit 1 Good${newline}{$newline$newline    // Bad: ordinary comment$newline    // [Given] near miss${newline}    x := 1; // inline Bad$newline}$newline// trailing comment at end of file"
    Assert-True ((ConvertTo-ReviewFixtureText -Text $untagged) -ceq (ConvertTo-PreviousFixtureText -Text $untagged)) 'Text without BDD tags must prepare exactly as before.'
    $keptComments = "// [GIVEN] a Good customer$newline// Ordinary Bad comment$newline"
    Assert-True ((ConvertTo-ReviewFixtureText -Text $keptComments -KeepComments) -ceq "// [GIVEN] a Eval customer$newline// Ordinary Eval comment$newline") 'keepComments must still keep every comment and neutralize Good/Bad.'
}
foreach ($label in '// [THEN] a Good result', '// [GIVEN] the bad customer', '// [WHEN] the Anti-pattern runs', '// [WHEN] the antipattern runs', '// [WHEN] an anti pattern runs') {
    Assert-True (Test-BddTagLineLabel -TagLineText $label) "Outcome label was not detected: '$label'"
}
foreach ($neutral in '// [THEN] the badge number is shown', '// [GIVEN] a goodwill entry', '// [WHEN] the sales line is created') {
    Assert-True (-not (Test-BddTagLineLabel -TagLineText $neutral)) "Neutral tag line was reported as an outcome label: '$neutral'"
}

# Corpus. Cases are mapped to their sources through the manifest IDs, not
# through the preparer: the first selected article of a domain is
# '<domain>-<kind>', every other one '<domain>-<slug>-<kind>'.
function Get-SelectedArticleSlugs {
    param([object] $DomainOverride)
    if (-not $DomainOverride) { return @() }
    if ($DomainOverride.PSObject.Properties.Name -contains 'articles') { return @($DomainOverride.articles | ForEach-Object { [string]$_ }) }
    if ($DomainOverride.PSObject.Properties.Name -contains 'article') { return @([string]$DomainOverride.article) }
    return @()
}
$fixtureManifest = & $manifestReader -Root $Root
$keepCommentsIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($entry in @($fixtureManifest.keepComments)) {
    $parts = ([string]$entry.article) -split '/'
    $keepDomain = $parts[2]
    $keepSlug = [IO.Path]::GetFileNameWithoutExtension($parts[3])
    $slugs = @(Get-SelectedArticleSlugs $fixtureManifest.overrides.$keepDomain)
    foreach ($kind in 'bad', 'good') {
        $manifestId = if ($slugs.Count -and $slugs[0] -ceq $keepSlug) { "$keepDomain-$kind" } else { "$keepDomain-$keepSlug-$kind" }
        $keepCommentsIds.Add((Get-OpaqueId $manifestId)) | Out-Null
    }
}
# Outside keepComments, no ordinary full-line comment and no near-miss tag survives anywhere.
foreach ($caseFile in Get-ChildItem -LiteralPath $prepared -Filter 'case-*.al' -File) {
    $caseId = [IO.Path]::GetFileNameWithoutExtension($caseFile.Name)
    if ($keepCommentsIds.Contains($caseId)) { continue }
    $tagLineNumbers = @(Get-BddTagLine -Text (Get-Content -LiteralPath $caseFile.FullName -Raw) | ForEach-Object Line)
    $lineNumber = 0
    foreach ($line in Get-Content -LiteralPath $caseFile.FullName) {
        $lineNumber++
        if ($line -match '^\s*//' -and $lineNumber -notin $tagLineNumbers) {
            throw "Prepared case $caseId kept a full-line comment that is not a BDD tag line: $line"
        }
    }
}
# Testing: each prepared input keeps exactly its source tag lines, removing
# them gives exactly the previous preparation, and the same file serves all
# three request formats.
$testingRequest = Get-Content -LiteralPath (Join-Path $prepared 'request-testing.json') -Raw | ConvertFrom-Json
$testingSlugs = @(Get-SelectedArticleSlugs $fixtureManifest.overrides.testing)
Assert-True ($testingSlugs.Count -gt 0) 'The testing domain must select articles explicitly.'
$tagInputCount = 0
for ($index = 0; $index -lt $testingSlugs.Count; $index++) {
    $slug = $testingSlugs[$index]
    foreach ($kind in 'bad', 'good') {
        $manifestId = if ($index -eq 0) { "testing-$kind" } else { "testing-$slug-$kind" }
        $caseId = Get-OpaqueId $manifestId
        $sourceText = Get-Content -LiteralPath (Join-Path $Root "microsoft/knowledge/testing/$slug.$kind.al") -Raw
        $preparedPath = Join-Path $prepared "$caseId.al"
        Assert-True (Test-Path -LiteralPath $preparedPath) "Missing prepared testing case $manifestId."
        $preparedText = Get-Content -LiteralPath $preparedPath -Raw
        # Set-Content appended one platform newline to the prepared text.
        if ($preparedText.EndsWith([Environment]::NewLine)) {
            $preparedText = $preparedText.Substring(0, $preparedText.Length - [Environment]::NewLine.Length)
        }
        $sourceTags = @(Get-BddTagLine -Text $sourceText | ForEach-Object Text)
        $preparedTags = @(Get-BddTagLine -Text $preparedText | ForEach-Object Text)
        Assert-True (($sourceTags -join "`n") -ceq ($preparedTags -join "`n")) "Prepared $manifestId does not keep exactly its source tag lines."
        Assert-True ((ConvertTo-PreviousFixtureText -Text $preparedText) -ceq (ConvertTo-PreviousFixtureText -Text $sourceText)) "Prepared $manifestId differs from the previous preparation by more than its tag lines."
        foreach ($tag in $preparedTags) {
            Assert-True ($tag -notmatch '\bEval\b') "A kept tag line in $manifestId carried a neutralized Good/Bad label: $tag"
        }
        $hasTests = $sourceText -match '\[Test\]'
        if ($slug -ceq 'test-feature-scenario-tags' -and $kind -eq 'bad') {
            Assert-True ($preparedTags.Count -eq 0) 'The test-feature-scenario-tags positive must stay untagged.'
        } elseif ($hasTests) {
            Assert-True ($preparedTags.Count -gt 0) "Selected testing sample $slug.$kind.al has [Test] procedures but no BDD tag lines."
        }
        if ($preparedTags.Count) { $tagInputCount++ }
        $single = Get-Content -LiteralPath (Join-Path $prepared "request-$caseId.json") -Raw | ConvertFrom-Json
        foreach ($request in $all, $testingRequest, $single) {
            $case = @($request.cases | Where-Object id -eq $caseId)
            Assert-True ($case.Count -eq 1 -and $case[0].file -ceq "$caseId.al") "Testing case $manifestId must occur once in each request format and point to its prepared file."
        }
    }
}
Assert-True ($tagInputCount -gt 0) 'No prepared testing case kept a BDD tag line.'

# The harness rejects an outcome label in a retained tag line before
# neutralization. It runs on a scratch copy of the inputs it reads.
$labelRoot = Join-Path $WorkDirectory 'label-root'
try {
    New-Item -ItemType Directory -Path $labelRoot | Out-Null
    foreach ($item in 'community', 'custom', 'docs', 'evaluation', 'microsoft', 'schemas', 'skills', 'tools') {
        $source = Join-Path $Root $item
        if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination $labelRoot -Recurse }
    }
    $snapshotPath = Join-Path $WorkDirectory 'effective-snapshot.json'
    $fixtureManifest | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $snapshotPath -Encoding utf8NoBOM
    $snapshotPrepared = Join-Path $WorkDirectory 'snapshot-prepared'
    $validation = @(& $runner -NoProfile -File $harness -Root $Root -ManifestPath $snapshotPath -PrepareDirectory $snapshotPrepared 2>&1) -join "`n"
    Assert-True ($LASTEXITCODE -eq 0) "Explicit effective snapshot failed: $validation"
    $defaultFiles = @(Get-ChildItem -LiteralPath $prepared -File | Sort-Object Name)
    $snapshotFiles = @(Get-ChildItem -LiteralPath $snapshotPrepared -File | Sort-Object Name)
    Assert-True (($defaultFiles.Name -join ',') -ceq ($snapshotFiles.Name -join ',')) 'Snapshot changed prepared file identities.'
    foreach ($file in $defaultFiles) {
        if ($file.Name -ceq 'knowledge-index.json') {
            $defaultIndex = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
            $snapshotIndex = Get-Content -LiteralPath (Join-Path $snapshotPrepared $file.Name) -Raw | ConvertFrom-Json
            $defaultIndex.PSObject.Properties.Remove('generatedAt')
            $snapshotIndex.PSObject.Properties.Remove('generatedAt')
            Assert-True (($defaultIndex | ConvertTo-Json -Depth 20 -Compress) -ceq
                ($snapshotIndex | ConvertTo-Json -Depth 20 -Compress)) 'Snapshot changed knowledge index beyond its generation timestamp.'
            continue
        }
        Assert-True ((Get-FileHash -LiteralPath $file.FullName).Hash -ceq
            (Get-FileHash -LiteralPath (Join-Path $snapshotPrepared $file.Name)).Hash) "Snapshot changed prepared content: $($file.Name)"
    }

    $localSlugs = @('database-trigger-setup-flags-may-only-be-set-to-true', 'isolated-event-rollback-does-not-undo-var-parameters')
    $localContext = 'Target Business Central 28, worldwide.'
    $localCleanContext = "Target Business Central 28, worldwide. This subscriber runs only in the demo data tool's generation session."
    $localEntry = [pscustomobject]@{ context = $localContext; cleanContexts = [pscustomobject]@{ 'demo-data' = $localCleanContext } }
    $legacyPath = Join-Path $labelRoot 'evaluation/review-fixtures.json'
    $legacyText = Get-Content -LiteralPath $legacyPath -Raw
    $legacy = & $manifestReader -Root $labelRoot -ManifestPath $legacyPath
    # Reuse already-prepared real pairs rather than broadening corpus coverage.
    $legacy.overrides.events.articles = @($legacy.overrides.events.articles | Where-Object { $_ -cnotin $localSlugs })
    $legacy | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $legacyPath -Encoding utf8NoBOM
    $localDirectory = Join-Path $labelRoot 'evaluation/articles/events'
    $localPath = Join-Path $localDirectory "$($localSlugs[0]).json"
    $otherPath = Join-Path $localDirectory "$($localSlugs[1]).json"
    # Reverse creation order must not affect case ordering.
    '{}' | Set-Content -LiteralPath $otherPath -Encoding utf8NoBOM
    $localJson = $localEntry | ConvertTo-Json -Depth 5
    $localJson | Set-Content -LiteralPath $localPath -Encoding utf8NoBOM
    $effective = & $manifestReader -Root $labelRoot
    $expectedSlugs = @($legacy.overrides.events.articles) + @(
        @($localSlugs) + @('register-workflow-libraries-through-extension-points') | Sort-Object -CaseSensitive
    )
    Assert-True (($effective.overrides.events.articles -join ',') -ceq ($expectedSlugs -join ',')) 'Local registrations changed the legacy anchor/order or did not append deterministically.'
    $snapshot = & $manifestReader -Root $labelRoot -ManifestPath $snapshotPath
    Assert-True (($snapshot.overrides.events.articles -join ',') -ceq ($fixtureManifest.overrides.events.articles -join ',')) 'Explicit snapshot included repository registrations.'
    $domainContext = 'Target Business Central 27, worldwide.'
    $legacy.overrides.events | Add-Member -NotePropertyName context -NotePropertyValue $domainContext
    $legacy | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $legacyPath -Encoding utf8NoBOM

    $changedPath = Join-Path $WorkDirectory 'registration-changes.txt'
    $localRelative = "evaluation/articles/events/$($localSlugs[0]).json"
    @($localRelative, "evaluation/articles/events/$($localSlugs[1]).json") |
        Set-Content -LiteralPath $changedPath -Encoding utf8NoBOM
    $localPrepared = Join-Path $WorkDirectory 'local-prepared'
    $validation = @(& $runner -NoProfile -File $harness -Root $labelRoot -ChangedPathsFile $changedPath -PrepareDirectory $localPrepared 2>&1) -join "`n"
    Assert-True ($LASTEXITCODE -eq 0) "Local registration preparation/changed coverage failed: $validation"
    $localAll = Get-Content -LiteralPath (Join-Path $localPrepared 'review-request.json') -Raw | ConvertFrom-Json
    $localDomain = Get-Content -LiteralPath (Join-Path $localPrepared 'request-events.json') -Raw | ConvertFrom-Json
    $localIds = @('bad', 'good', 'clean-demo-data' | ForEach-Object { Get-OpaqueId "events-$($localSlugs[0])-$_" })
    foreach ($id in $localIds) {
        $single = Get-Content -LiteralPath (Join-Path $localPrepared "request-$id.json") -Raw | ConvertFrom-Json
        $expectedContext = if ($id -ceq $localIds[2]) { $localCleanContext } else { $localContext }
        foreach ($request in $localAll, $localDomain, $single) {
            $case = @($request.cases | Where-Object id -CEQ $id)
            Assert-True ($case.Count -eq 1 -and $case[0].context -ceq $expectedContext) 'Local article context/control changed between request formats.'
            Assert-True ((@($case[0].PSObject.Properties.Name | Sort-Object) -join ',') -ceq 'context,file,id') 'Local registration metadata leaked into model input.'
        }
    }
    $otherId = Get-OpaqueId "events-$($localSlugs[1])-bad"
    $otherCase = $localDomain.cases | Where-Object id -CEQ $otherId
    Assert-True ($otherCase.context -ceq $domainContext) 'Local context leaked to another registration or lost domain-context inheritance.'
    $coverageSnapshot = Join-Path $WorkDirectory 'coverage-snapshot.json'
    $legacy | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $coverageSnapshot -Encoding utf8NoBOM
    $validation = @(& $runner -NoProfile -File $harness -Root $labelRoot -ManifestPath $coverageSnapshot -ChangedPathsFile $changedPath 2>&1) -join "`n"
    Assert-True ($LASTEXITCODE -eq 1 -and $validation.Contains("Changed paired article is not selected for evaluation and has no coverage waiver: microsoft/knowledge/events/$($localSlugs[0]).md")) 'Registration-only paths did not engage changed-pair coverage under an explicit snapshot.'
    Remove-Item -LiteralPath $localPath
    $localRelative | Set-Content -LiteralPath $changedPath -Encoding utf8NoBOM
    $validation = @(& $runner -NoProfile -File $harness -Root $labelRoot -ChangedPathsFile $changedPath 2>&1) -join "`n"
    Assert-True ($LASTEXITCODE -eq 1 -and $validation.Contains('Changed paired article is not selected')) 'Deleting a registration silently removed coverage.'
    $localJson | Set-Content -LiteralPath $localPath -Encoding utf8NoBOM

    $localResults = [pscustomobject]@{ cases = @($localAll.cases | ForEach-Object { [pscustomobject]@{ id = $_.id; findings = @() } }) }
    ($localResults.cases | Where-Object id -CEQ $localIds[0]).findings = @("microsoft/knowledge/events/$($localSlugs[0]).md")
    $localResultsPath = Join-Path $WorkDirectory 'local-results.json'
    $localResults | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $localResultsPath -Encoding utf8NoBOM
    $score = @(& $runner -NoProfile -File $harness -Root $labelRoot -ResultsPath $localResultsPath 2>&1) -join "`n"
    Assert-True ($LASTEXITCODE -eq 1 -and -not $score.Contains("events-$($localSlugs[0])-bad:")) 'Local exact-primary result was not accepted independently of other missing positives.'
    ($localResults.cases | Where-Object id -CEQ $localIds[0]).findings = @("microsoft/knowledge/events/$($localSlugs[1]).md")
    ($localResults.cases | Where-Object id -CEQ $localIds[1]).findings = @("microsoft/knowledge/events/$($localSlugs[0]).md")
    ($localResults.cases | Where-Object id -CEQ $localIds[2]).findings = @("microsoft/knowledge/events/$($localSlugs[0]).md")
    $localResults | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $localResultsPath -Encoding utf8NoBOM
    $score = @(& $runner -NoProfile -File $harness -Root $labelRoot -ResultsPath $localResultsPath 2>&1) -join "`n"
    Assert-True ($LASTEXITCODE -eq 1 -and $score.Contains("events-$($localSlugs[0])-bad: missing expected finding(s)") -and
        $score.Contains("events-$($localSlugs[0])-bad: unexpected finding(s)") -and
        $score.Contains("events-$($localSlugs[0])-good: clean control produced finding(s)") -and
        $score.Contains("events-$($localSlugs[0])-clean-demo-data: clean control produced finding(s)")) 'Local registrations weakened exact-primary, extra-finding or clean-control scoring.'
    $localResults.cases = @($localResults.cases | Where-Object id -CNE $localIds[2])
    $localResults | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $localResultsPath -Encoding utf8NoBOM
    $score = @(& $runner -NoProfile -File $harness -Root $labelRoot -ResultsPath $localResultsPath 2>&1) -join "`n"
    Assert-True ($LASTEXITCODE -eq 1 -and $score.Contains("Results missing case: events-$($localSlugs[0])-clean-demo-data")) 'Local clean controls became optional.'

    foreach ($invalid in @(
        @{ json = '{'; message = 'Invalid fixture registration' },
        @{ json = '[]'; message = 'must be an object' },
        @{ json = '{"select":true}'; message = 'unknown property' },
        @{ json = '{"context":" "}'; message = 'non-empty string' },
        @{ json = '{"cleanContexts":{}}'; message = 'requires an object and a context' },
        @{ json = '{"context":"BC 28","cleanContexts":{"Bad_Name":"BC 28"}}'; message = 'lowercase hyphenated' },
        @{ json = '{"context":"BC 28","cleanContexts":{"control":""}}'; message = 'non-empty strings' },
        @{ json = '{"context":"BC 28","context":"BC 29"}'; message = 'duplicate property' },
        @{ json = '{"context":"BC 28","cleanContexts":{"control":"BC 28","control":"BC 29"}}'; message = 'duplicate property' }
    )) {
        $invalid.json | Set-Content -LiteralPath $localPath -Encoding utf8NoBOM
        $failed = $false
        try { & $manifestReader -Root $labelRoot | Out-Null }
        catch {
            Assert-True ($_.Exception.Message.Contains($invalid.message)) "Unexpected registration error: $($_.Exception.Message)"
            $failed = $true
        }
        Assert-True $failed "Invalid local registration accepted: $($invalid.json)"
    }
    # Even malformed repository metadata cannot affect an explicit snapshot.
    $snapshot = & $manifestReader -Root $labelRoot -ManifestPath $snapshotPath
    Assert-True (($snapshot.overrides.events.articles -join ',') -ceq ($fixtureManifest.overrides.events.articles -join ',')) 'Malformed local metadata affected an explicit snapshot.'
    $localJson | Set-Content -LiteralPath $localPath -Encoding utf8NoBOM
    $duplicatePath = Join-Path $localDirectory 'reset-ishandled-only-when-the-value-can-carry-over.json'
    '{}' | Set-Content -LiteralPath $duplicatePath -Encoding utf8NoBOM
    $failed = $false
    try { & $manifestReader -Root $labelRoot | Out-Null }
    catch { Assert-True ($_.Exception.Message.Contains('Duplicate fixture registration')) 'Legacy selection collision was not explicit.'; $failed = $true }
    Assert-True $failed 'Duplicate local/legacy registration accepted.'
    Remove-Item -LiteralPath $duplicatePath
    if ($null -eq $legacy.overrides.events.PSObject.Properties['articleOverrides']) {
        $legacy.overrides.events | Add-Member -NotePropertyName articleOverrides -NotePropertyValue ([pscustomobject]@{})
    }
    $legacy.overrides.events.articleOverrides | Add-Member -NotePropertyName $localSlugs[0] -NotePropertyValue $localEntry
    $legacy | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $legacyPath -Encoding utf8NoBOM
    $failed = $false
    try { & $manifestReader -Root $labelRoot | Out-Null }
    catch { Assert-True ($_.Exception.Message.Contains('Conflicting fixture registration')) 'Legacy context collision was not explicit.'; $failed = $true }
    Assert-True $failed 'Conflicting local/legacy context accepted.'
    $legacyText | Set-Content -LiteralPath $legacyPath -Encoding utf8NoBOM -NoNewline
    Remove-Item -LiteralPath $localPath, $otherPath

    $unknownPath = Join-Path $localDirectory 'not-a-registered-article.json'
    '{}' | Set-Content -LiteralPath $unknownPath -Encoding utf8NoBOM
    $validation = @(& $runner -NoProfile -File $harness -Root $labelRoot 2>&1) -join "`n"
    Assert-True ($LASTEXITCODE -eq 1 -and $validation.Contains('override article does not exist: not-a-registered-article.md')) 'Registration of a missing article was accepted.'
    Remove-Item -LiteralPath $unknownPath
    $invalidPath = Join-Path $localDirectory 'Invalid_Name.json'
    '{}' | Set-Content -LiteralPath $invalidPath -Encoding utf8NoBOM
    $failed = $false
    try { & $manifestReader -Root $labelRoot | Out-Null }
    catch { Assert-True ($_.Exception.Message.Contains('Invalid fixture registration path')) 'Noncanonical registration path was not explicit.'; $failed = $true }
    Assert-True $failed 'Noncanonical registration path accepted.'
    Remove-Item -LiteralPath $invalidPath

    $conventionPairs = @(
        foreach ($layer in 'microsoft', 'community', 'custom') {
            $directory = Join-Path $labelRoot "$layer/knowledge/appsource"
            if (-not (Test-Path -LiteralPath $directory -PathType Container)) { continue }
            Get-ChildItem -LiteralPath $directory -File -Filter '*.md' |
                Where-Object { (Test-Path ($_.FullName -replace '\.md$', '.good.al')) -and (Test-Path ($_.FullName -replace '\.md$', '.bad.al')) }
        }
    ) | Sort-Object BaseName -Unique | Select-Object -First 2
    Assert-True ($conventionPairs.Count -eq 2) 'Convention regression requires two real appsource pairs.'
    $conventionDirectory = Join-Path $labelRoot 'evaluation/articles/appsource'
    New-Item -ItemType Directory -Path $conventionDirectory | Out-Null
    foreach ($pair in $conventionPairs) { '{}' | Set-Content -LiteralPath (Join-Path $conventionDirectory "$($pair.BaseName).json") -Encoding utf8NoBOM }
    $effective = & $manifestReader -Root $labelRoot
    Assert-True (($effective.overrides.appsource.articles -join ',') -ceq ($conventionPairs.BaseName -join ',')) 'Local registration replaced or duplicated the convention-selected anchor.'
    foreach ($pair in $conventionPairs) { Remove-Item -LiteralPath (Join-Path $conventionDirectory "$($pair.BaseName).json") }

    $labelSample = Join-Path $labelRoot 'microsoft/knowledge/testing/test-one-when-per-test.good.al'
    $labelText = "// [FEATURE] Good pricing`n" + (Get-Content -LiteralPath $labelSample -Raw)
    Set-Content -LiteralPath $labelSample -Value $labelText -Encoding utf8NoBOM -NoNewline
    $validation = @(& $runner -NoProfile -File (Join-Path $labelRoot 'tools/Test-ReviewFixtures.ps1') -Root $labelRoot 2>&1) -join "`n"
    Assert-True ($LASTEXITCODE -eq 1 -and $validation.Contains('microsoft/knowledge/testing/test-one-when-per-test.good.al:1: retained BDD tag line names an outcome')) "An outcome label in a retained tag line was not diagnosed: $validation"
}
finally {
    Remove-Item -LiteralPath $labelRoot -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "Review fixture context regression checks PASSED: snapshots, article-local registration/coverage/scoring, request formats, isolation, neutralization, invalid overrides, and BDD tag retention ($tagInputCount tagged inputs)." -ForegroundColor Green
# Expected negative subprocesses must not determine a successful CI step exit.
exit 0
