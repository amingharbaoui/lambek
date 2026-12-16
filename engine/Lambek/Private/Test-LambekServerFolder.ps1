function Test-LambekServerFolder {
    # Why a folder cannot be a place to work in on a server, or nothing when it can: it must be a full path in the
    # style of that server, and not the whole disk. (The server checks its own system folders again on its side.)
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Path,

        [switch] $Windows
    )

    # (A path arrives without its last separator: "C:\" as "C:", "/" as an empty path)
    if ($Windows) {
        if ($Path -match '^[A-Za-z]:\\?$') { return 'is a whole drive; name a folder in it.' }
        if ($Path -notmatch '^[A-Za-z]:\\') { return 'must be a full Windows path, like D:\Logs.' }
    }
    else {
        if ($Path -eq '') { return 'is the whole disk; name a folder in it.' }
        if (-not $Path.StartsWith('/')) { return 'must be a full Linux path, like /var/log/app.' }
    }
    if ($Path -match '(^|[\\/])\.\.?([\\/]|$)') { return 'must not contain . or .. parts.' }
    return $null
}
