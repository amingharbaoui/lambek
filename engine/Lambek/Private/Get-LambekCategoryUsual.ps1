function Get-LambekCategoryUsual {
    param([string] $Sentence, [string] $Language)

    # A sentence that says what holds "normalement": the same sentence without that word ("les oiseaux volent"), and
    # with the article the language puts before a kind when the word took its place ("birds fly" is "all birds fly").
    # Nothing when the sentence has no such word
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $usual = $data['Usually']
    if (-not $usual) { return }
    foreach ($rule in @($usual['Most'])) {
        if (-not $rule) { continue }
        if ([regex]::IsMatch($Sentence, "(?i)$($rule[0])")) { return [regex]::Replace($Sentence, "(?i)$($rule[0])", "$($rule[1])").Trim() }
    }
    foreach ($word in @($usual['Words']) | Sort-Object { -"$_".Length }) {
        $phrase = [regex]::Escape("$word") -replace "['\u2019]", "['\u2019]"
        $pattern = "(?i)\s*,?\s*(?<![\p{L}])$phrase(?![\p{L}])\s*,?\s*"
        if (-not [regex]::IsMatch($Sentence, $pattern)) { continue }
        $rest = ([regex]::Replace($Sentence, $pattern, ' ') -replace '\s+', ' ').Trim(' ', ',')
        if (-not $rest) { return }
        $found = @($rest)
        if ($usual['Prefix'] -and -not $rest.StartsWith("$($usual['Prefix'])", [System.StringComparison]::OrdinalIgnoreCase)) { $found += "$($usual['Prefix'])$rest" }
        return $found
    }
}
