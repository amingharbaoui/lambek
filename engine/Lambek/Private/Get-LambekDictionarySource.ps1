function Get-LambekDictionarySource {
    param([string] $Language)

    # The dictionary a kind of a word was found in, by its name: the wordnet of the language, which gives the meanings of
    # its words, and the one that links the meanings ("WOLF 1.0b, Open English WordNet 2022"); each once
    $dictionary = Get-LambekDictionary -Language $Language
    if ($dictionary -isnot [LambekDictionary]) { return '' }
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($kind in @($Language, 'graph')) {
        $own = $null
        if (-not $dictionary.SourcesOf.TryGetValue($kind, [ref] $own) -or $own.Count -eq 0) { continue }
        # (the first source of a file is the wordnet it was built from; the others give the forms of the words)
        $name = (("$($own[0])" -split ',')[0] -replace '\s+from\s.*$', '').Trim()
        if ($name -and -not $names.Contains($name)) { $names.Add($name) }
    }
    return ($names -join ', ')
}
