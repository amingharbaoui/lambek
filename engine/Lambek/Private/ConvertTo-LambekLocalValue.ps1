function ConvertTo-LambekLocalValue {
    param([hashtable] $Action, [string] $Name, [object] $Value, [string] $Language)

    # A value named by the words of a parameter: the first of its words that belongs to this language
    $parameter = @($Action.Parameters | Where-Object { $_.Name -eq $Name })[0]
    if (-not $parameter -or -not $parameter.ContainsKey('Words') -or $Value -isnot [string]) { return $Value }
    $pack = $null
    foreach ($candidate in $script:Packs.Values) { if (@($candidate.Actions | Where-Object { $_.Id -eq $Action.Id }).Count -gt 0) { $pack = $candidate } }
    # A value that is already a word of this language stays as it is
    if ($pack -and $pack.Words.ContainsKey($Language) -and $pack.Words[$Language].ContainsKey($Value.ToLowerInvariant())) { return $Value }
    foreach ($word in @($parameter.Words.Keys | Sort-Object)) {
        if ($parameter.Words[$word] -cne $Value) { continue }
        if ($pack -and $pack.Words.ContainsKey($Language) -and $pack.Words[$Language].ContainsKey($word)) {
            # The word as the pack writes it, unless it is only the value in lower case
            if ($word -ne $Value.ToLowerInvariant()) { return $word }
        }
    }
    return $Value
}
