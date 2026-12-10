# Opt-in discovery trace shared by the bounded retrieval helpers.
# Off unless BCQUALITY_DISCOVERY_TRACE names an absolute .jsonl file path.
# Records contain relative BCQuality paths, hashes, counts and stable error
# categories only: never source code, article bodies or absolute local paths.
#requires -Version 7.2
Set-StrictMode -Version Latest

function Get-DiscoveryTracePath {
    $path = [Environment]::GetEnvironmentVariable('BCQUALITY_DISCOVERY_TRACE')
    if ([string]::IsNullOrEmpty($path)) {
        return $null
    }
    if ([string]::IsNullOrWhiteSpace($path) -or -not [IO.Path]::IsPathFullyQualified($path) -or
        -not $path.EndsWith('.jsonl', [StringComparison]::OrdinalIgnoreCase)) {
        throw "BCQUALITY_DISCOVERY_TRACE must be an absolute .jsonl file path: '$path'"
    }
    $parent = [IO.Path]::GetDirectoryName($path)
    if (-not [IO.Directory]::Exists($parent)) {
        throw "BCQUALITY_DISCOVERY_TRACE directory does not exist: $parent"
    }
    return $path
}

function Write-DiscoveryTrace {
    param(
        [Parameter(Mandatory)] [string] $Path,
        [Parameter(Mandatory)] [Collections.IDictionary] $Record
    )

    # LF-terminated compact JSON keeps records byte-identical across platforms.
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes(
        (ConvertTo-Json -InputObject $Record -Depth 10 -Compress) + "`n"
    )
    for ($attempt = 1; ; $attempt++) {
        try {
            $stream = [IO.FileStream]::new(
                $Path, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::Read
            )
            try {
                $stream.Write($bytes, 0, $bytes.Length)
            }
            finally {
                $stream.Dispose()
            }
            return
        }
        catch [IO.IOException] {
            if ($attempt -ge 50) {
                throw "Cannot append discovery trace record to ${Path}: $($_.Exception.Message)"
            }
            Start-Sleep -Milliseconds 20
        }
        catch {
            throw "Cannot append discovery trace record to ${Path}: $($_.Exception.Message)"
        }
    }
}

function Get-DiscoveryErrorCategory {
    param([Parameter(Mandatory)] [System.Management.Automation.ErrorRecord] $ErrorRecord)

    if ($ErrorRecord.Exception -is [System.Management.Automation.PipelineStoppedException]) { return 'stopped' }
    $message = [string]$ErrorRecord.Exception.Message
    foreach ($rule in @(
        @('trace-configuration', 'BCQUALITY_DISCOVERY_TRACE|discovery trace record'),
        @('snapshot-mismatch', 'Snapshot changed|snapshot changed|does not belong to this exact path batch|Continuation requires Snapshot|Invalid Offset='),
        @('batch-too-large', 'exceeds MaxArticles'),
        @('response-too-large', 'MaxBytes'),
        @('sample-link', 'Sample is not linked|Sample article is absent|exact sample path'),
        @('path-not-indexed', 'absent from the prepared index'),
        @('hash-mismatch', 'hash does not match'),
        @('invalid-path', 'Invalid knowledge path|Expected an exact|does not exist with exact casing|Linked knowledge paths|is not a file|Duplicate requested path|Layer disabled for path'),
        @('invalid-utf8', 'strict UTF-8'),
        @('invalid-request', 'EnabledLayers|context|Technologies'),
        @('index-unavailable', 'Knowledge index|knowledge index|prepared index|Index layer coverage|Index row|BCQuality root|Linked BCQuality roots')
    )) {
        if ($message -match $rule[1]) { return $rule[0] }
    }
    return 'other'
}

function Protect-DiscoveryErrorText {
    param([string] $Text)

    # Absolute local paths can identify a machine or user; relative BCQuality paths are kept.
    $Text = $Text -replace '\\\\[^\s''"]+', '<absolute-path>'
    $Text = $Text -replace '\b[A-Za-z]:[\\/][^\s''"]*', '<absolute-path>'
    $Text = $Text -replace '(?<![\w./-])/[^\s''"]*/[^\s''"]*', '<absolute-path>'
    if ($Text.Length -gt 300) {
        $Text = $Text.Substring(0, 300)
    }
    return $Text
}

function Write-DiscoveryFailureTrace {
    param(
        [string] $Path,
        [Parameter(Mandatory)] [string] $Tool,
        [Parameter(Mandatory)] [Collections.IDictionary] $Request,
        [Parameter(Mandatory)] [System.Management.Automation.ErrorRecord] $ErrorRecord
    )

    if (-not $Path) {
        return
    }
    $record = [ordered]@{ v = 1; tool = $Tool; failed = $true }
    foreach ($key in $Request.Keys) {
        $value = $Request[$key]
        if ($key -ceq 'requested') {
            # Keep only canonical relative knowledge paths; count anything else.
            $valid = @(@($value) | ForEach-Object { [string]$_ } | Where-Object {
                $_ -cmatch '^(microsoft|community|custom)/knowledge/[A-Za-z0-9._-]+/[A-Za-z0-9._/-]+$' -and $_ -notmatch '(^|/)\.\.?(/|$)'
            })
            $record.requested = $valid
            $invalid = @($value).Count - $valid.Count
            if ($invalid) { $record.invalidRequested = $invalid }
        }
        elseif ($key -ceq 'domain') {
            if ([string]$value -cmatch '^[a-z0-9][a-z0-9-]*$') { $record.domain = [string]$value }
            else { $record.invalidDomain = $true }
        }
        else {
            $record[$key] = $value
        }
    }
    $record.errorType = $ErrorRecord.Exception.GetType().FullName
    $record.errorCategory = Get-DiscoveryErrorCategory -ErrorRecord $ErrorRecord
    $record.error = Protect-DiscoveryErrorText -Text ((([string]$ErrorRecord.Exception.Message) -split "\r?\n")[0])
    try {
        Write-DiscoveryTrace -Path $Path -Record $record
    }
    catch {
        # Never mask the helper's original failure with a trace-write failure.
    }
}
