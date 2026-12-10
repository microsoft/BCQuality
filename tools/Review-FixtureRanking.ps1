# Deterministic keyword ranker used by the review fixture cutoff and the
# offline discovery baseline. It is evaluation tooling, not catalog retrieval.
function Get-RankedArticles {
    param(
        [object[]] $Articles,
        [string] $CaseText,
        [int] $Limit = 10
    )

    if ($Articles.Count -le $Limit) {
        return @($Articles)
    }

    $normalized = (($CaseText.ToLowerInvariant() -replace '[^a-z0-9]+', ' ') -replace '\s+', ' ').Trim()
    $compact = $normalized -replace ' ', ''
    $ranked = foreach ($article in $Articles) {
        $score = 0
        foreach ($keyword in @($article.keywords)) {
            $keywordText = ([string]$keyword).ToLowerInvariant()
            $keywordCompact = $keywordText -replace '[^a-z0-9]+', ''
            if ($keywordCompact -and $compact.Contains($keywordCompact)) {
                $score += 8
            }
            foreach ($part in @($keywordText -split '[^a-z0-9]+')) {
                if (($part.Length -ge 4) -and ($normalized -match "(^| )$([regex]::Escape($part))( |$)")) {
                    $score += 1
                }
            }
        }
        $topicText = "$($article.title) $($article.description) $($article.path)".ToLowerInvariant()
        foreach ($term in @($normalized -split ' ' | Where-Object Length -ge 5 | Sort-Object -Unique)) {
            if ($topicText.Contains($term)) {
                $score += 0.25
            }
        }
        [pscustomobject]@{ score = $score; path = [string]$article.path; article = $article }
    }

    return @(
        $ranked |
            Sort-Object @{ Expression = 'score'; Descending = $true }, @{ Expression = 'path'; Descending = $false } |
            Select-Object -First $Limit |
            ForEach-Object article
    )
}
