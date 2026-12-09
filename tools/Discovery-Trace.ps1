# Opt-in discovery trace shared by the bounded retrieval helpers.
# Off unless BCQUALITY_DISCOVERY_TRACE names an absolute .jsonl file path.
# Records contain BCQuality paths, hashes and counts only, never source code.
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
    # The first line of the helper's own error names BCQuality paths only; cap it to keep records small.
    $message = (([string]$ErrorRecord.Exception.Message) -split "\r?\n")[0]
    if ($message.Length -gt 300) {
        $message = $message.Substring(0, 300)
    }
    $record = [ordered]@{ v = 1; tool = $Tool; failed = $true }
    foreach ($key in $Request.Keys) {
        $record[$key] = $Request[$key]
    }
    $record.errorType = $ErrorRecord.Exception.GetType().FullName
    $record.error = $message
    try {
        Write-DiscoveryTrace -Path $Path -Record $record
    }
    catch {
        # Never mask the helper's original failure with a trace-write failure.
    }
}
