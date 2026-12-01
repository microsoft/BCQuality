<#
.SYNOPSIS
    Reads the legacy fixture manifest and article-local registrations.

.DESCRIPTION
    An explicit ManifestPath is a complete snapshot: repository registrations
    are not added to it. Otherwise, registrations extend the legacy selections
    without changing their order or the convention-selected first case.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $Root,
    [string] $ManifestPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Root = (Resolve-Path -LiteralPath $Root).Path
$snapshot = -not [string]::IsNullOrWhiteSpace($ManifestPath)
if (-not $snapshot) {
    $ManifestPath = Join-Path $Root 'evaluation/review-fixtures.json'
}
if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
    throw "Review fixture manifest not found: $ManifestPath"
}
$manifest = Get-Content -LiteralPath $ManifestPath -Raw | ConvertFrom-Json
$registrationsRoot = Join-Path $Root 'evaluation/articles'
if ($snapshot -or -not (Test-Path -LiteralPath $registrationsRoot -PathType Container)) {
    return $manifest
}

function Assert-UniqueProperties {
    param([System.Text.Json.JsonElement] $Element, [string] $Path)

    if ($Element.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) { return }
    $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($property in $Element.EnumerateObject()) {
        if (-not $names.Add($property.Name)) {
            throw "Fixture registration '$Path' contains duplicate property '$($property.Name)'."
        }
        Assert-UniqueProperties -Element $property.Value -Path $Path
    }
}

$registrations = @(
    foreach ($file in Get-ChildItem -LiteralPath $registrationsRoot -Recurse -File -Filter '*.json') {
        $relative = [IO.Path]::GetRelativePath($registrationsRoot, $file.FullName).Replace('\', '/')
        if ($relative -cnotmatch '^([a-z0-9]+(?:-[a-z0-9]+)*)/([a-z0-9]+(?:-[a-z0-9]+)*)\.json$') {
            throw "Invalid fixture registration path '$relative'; expected <domain>/<article-slug>.json."
        }
        $domain = $Matches[1]
        $slug = $Matches[2]
        $text = (Get-Content -LiteralPath $file.FullName -Raw).TrimStart([char]0xfeff)
        try {
            $document = [System.Text.Json.JsonDocument]::Parse($text)
        } catch [System.Text.Json.JsonException] {
            throw "Invalid fixture registration '$relative': $($_.Exception.Message)"
        }
        try {
            if ($document.RootElement.ValueKind -ne [System.Text.Json.JsonValueKind]::Object) {
                throw "Fixture registration '$relative' must be an object."
            }
            Assert-UniqueProperties -Element $document.RootElement -Path $relative
        } finally {
            $document.Dispose()
        }
        $entry = $text | ConvertFrom-Json
        $entryProperties = @($entry.PSObject.Properties | ForEach-Object Name)
        foreach ($name in $entryProperties) {
            if ($name -cnotin 'context', 'cleanContexts') {
                throw "Fixture registration '$relative' has unknown property '$name'."
            }
        }
        if ($entryProperties -contains 'context') {
            if ($entry.context -isnot [string] -or [string]::IsNullOrWhiteSpace($entry.context)) {
                throw "Fixture registration '$relative' context must be a non-empty string."
            }
        }
        if ($entryProperties -contains 'cleanContexts') {
            if ($entryProperties -notcontains 'context' -or
                $entry.cleanContexts -isnot [pscustomobject]) {
                throw "Fixture registration '$relative' cleanContexts requires an object and a context."
            }
            foreach ($control in $entry.cleanContexts.PSObject.Properties) {
                if ($control.Name -cnotmatch '^[a-z0-9]+(?:-[a-z0-9]+)*$' -or
                    $control.Value -isnot [string] -or [string]::IsNullOrWhiteSpace($control.Value)) {
                    throw "Fixture registration '$relative' cleanContexts requires lowercase hyphenated names and non-empty strings."
                }
            }
        }
        [pscustomobject]@{ Domain = $domain; Slug = $slug; Entry = $entry; Path = $relative }
    }
)
if (-not $registrations.Count) { return $manifest }
if ($manifest.PSObject.Properties.Name -notcontains 'overrides') {
    $manifest | Add-Member -NotePropertyName overrides -NotePropertyValue ([pscustomobject]@{})
}
if ($manifest.overrides -isnot [pscustomobject]) { throw 'Fixture manifest overrides must be an object.' }

foreach ($group in $registrations | Group-Object Domain) {
    $domain = $group.Name
    $override = if ($null -ne $manifest.overrides.PSObject.Properties[$domain]) {
        $manifest.overrides.$domain
    } else {
        [pscustomobject]@{}
    }
    if ($override -isnot [pscustomobject]) { throw "${domain}: fixture override must be an object." }
    $hasArticle = $null -ne $override.PSObject.Properties['article']
    $hasArticles = $null -ne $override.PSObject.Properties['articles']
    if ($hasArticle -and $hasArticles) { throw "${domain}: override must specify either 'article' or 'articles', not both." }
    $legacy = @(if ($hasArticles) { $override.articles } elseif ($hasArticle) { $override.article })
    if ($hasArticles -and -not $legacy.Count) { throw "${domain}: override 'articles' must contain at least one article." }
    if (($null -ne $override.PSObject.Properties['articleOverrides']) -and
        $override.articleOverrides -isnot [pscustomobject]) {
        throw "${domain}: articleOverrides must be an object."
    }
    $legacySlugs = @($legacy | ForEach-Object {
        $name = [string]$_
        if ($name.EndsWith('.md')) { [IO.Path]::GetFileNameWithoutExtension($name) } else { $name }
    })
    $selected = [Collections.Generic.List[string]]::new()
    foreach ($name in $legacy) { $selected.Add([string]$name) }
    if (-not $hasArticle -and -not $hasArticles) {
        # Only the slug is needed here; the harness resolves its winning layer.
        $first = @(
            foreach ($layer in 'microsoft', 'community', 'custom') {
                $directory = Join-Path $Root "$layer/knowledge/$domain"
                if (-not (Test-Path -LiteralPath $directory -PathType Container)) { continue }
                Get-ChildItem -LiteralPath $directory -File -Filter '*.md' |
                    Where-Object {
                        (Test-Path -LiteralPath (Join-Path $directory "$($_.BaseName).good.al") -PathType Leaf) -and
                        (Test-Path -LiteralPath (Join-Path $directory "$($_.BaseName).bad.al") -PathType Leaf)
                    } | ForEach-Object BaseName
            }
        ) | Sort-Object -Unique | Select-Object -First 1
        if ($first) { $selected.Add([string]$first) }
    }
    $slugs = [string[]]@($group.Group.Slug)
    [Array]::Sort($slugs, [StringComparer]::Ordinal)
    foreach ($slug in $slugs) {
        $registration = $group.Group | Where-Object Slug -CEQ $slug
        if ($legacySlugs -icontains $slug) {
            throw "Duplicate fixture registration '$($registration.Path)': article is already selected in the legacy manifest."
        }
        if (($null -ne $override.PSObject.Properties['articleOverrides']) -and
            ($null -ne $override.articleOverrides.PSObject.Properties[$slug])) {
            throw "Conflicting fixture registration '$($registration.Path)': legacy articleOverrides already contains this article."
        }
        if ($selected -cnotcontains $slug) { $selected.Add($slug) }
        if (@($registration.Entry.PSObject.Properties).Count) {
            if ($null -eq $override.PSObject.Properties['articleOverrides']) {
                $override | Add-Member -NotePropertyName articleOverrides -NotePropertyValue ([pscustomobject]@{})
            }
            if ($override.articleOverrides -isnot [pscustomobject]) { throw "${domain}: articleOverrides must be an object." }
            $override.articleOverrides | Add-Member -NotePropertyName $slug -NotePropertyValue $registration.Entry
        }
    }
    $override.PSObject.Properties.Remove('article')
    $override | Add-Member -NotePropertyName articles -NotePropertyValue @($selected) -Force
    $manifest.overrides | Add-Member -NotePropertyName $domain -NotePropertyValue $override -Force
}
return $manifest
