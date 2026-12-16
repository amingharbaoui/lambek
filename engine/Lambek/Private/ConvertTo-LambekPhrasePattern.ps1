function ConvertTo-LambekPhrasePattern {
    param([string] $Phrase)

    # A phrase as whole words, its apostrophes either way ("d'" or the other apostrophe), its last letter not followed by another
    $escaped = [regex]::Escape($Phrase.Trim()) -replace "['\u2019]", "['\u2019]"
    $end = '(?![\p{L}])'
    if ($Phrase -match "['\u2019]$") { $end = '' }
    return "(?<![\p{L}])$escaped$end"
}
