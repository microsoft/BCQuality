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
