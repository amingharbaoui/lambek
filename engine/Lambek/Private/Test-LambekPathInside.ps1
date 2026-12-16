function Test-LambekPathInside {
    # Whether a path is the folder given or inside it (not the other way round), the case of the letters aside
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter(Mandatory)]
        [string] $Folder
    )

    $inner = $Path.Replace('/', '\').TrimEnd('\').ToLowerInvariant()
    $outer = $Folder.Replace('/', '\').TrimEnd('\').ToLowerInvariant()
    # (a whole drive, "C:\", or the root "/", is every path on it)
    return $inner -eq $outer -or $inner.StartsWith("$outer\")
}
