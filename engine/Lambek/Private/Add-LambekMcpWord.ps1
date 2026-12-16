function Add-LambekMcpWord {
    param(
        [hashtable] $Words,
        [string] $Word,
        [string] $Type
    )

    if (-not $Words.ContainsKey($Word)) { $Words[$Word] = @() }
    if ($Type -notin $Words[$Word]) { $Words[$Word] += $Type }
}
