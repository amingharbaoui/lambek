function Add-LambekQuote {
    param([object] $Value, [hashtable] $Units, [switch] $All)

    # Only text that is not a word of the language (an extension, a kind, "Directory") goes between quotes
    if ($Value -isnot [string] -or $Value.StartsWith('.') -or $Units.ContainsKey($Value)) { return $Value }
    # Unless all are asked: a path or a file name without a space reads back as it is
    $clean = $Value -notmatch '[\s;$`''"]'
    $path = $Value -match '^(?:[A-Za-z]:\\|\\\\|~?/|\.{1,2}[\\/])' -or $Value -match '^[\w-]+\.[A-Za-z][A-Za-z0-9]{0,4}$'
    if (-not $All -and $clean -and $path) { return $Value }
    $open = '"'
    $close = '"'
    if ($Units.ContainsKey('Quotes')) { $open = $Units['Quotes'][0]; $close = $Units['Quotes'][1] }
    return "$open$Value$close"
}
