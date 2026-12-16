function Split-LambekMcpName {
    param([string] $Name)

    # getUser, read_text_file, admin.tools.list
    $spaced = $Name -creplace '(?<=[a-z0-9])(?=[A-Z])', ' ' -replace '[_.\-\s]+', ' '
    return @($spaced.ToLowerInvariant() -split ' ' | Where-Object { $_ -match '^[a-z][a-z0-9]*$' })
}
