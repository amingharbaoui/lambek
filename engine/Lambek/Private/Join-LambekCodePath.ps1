function Join-LambekCodePath {
    param([string] $Parent, [string] $Name)

    # The separator the parent already uses: a Windows path gets "\", any other "/"
    $separator = '/'
    if ($Parent -match '^[A-Za-z]:' -or $Parent.StartsWith('\\') -or ($Parent.Contains('\') -and -not $Parent.Contains('/'))) { $separator = '\' }
    if ($Parent.EndsWith('/') -or $Parent.EndsWith('\')) { return "$Parent$Name" }
    return "$Parent$separator$Name"
}
