function Find-LambekPhraseAtStart {
    param([string] $Text, [object[]] $Phrases)

    # The longest of the phrases the text starts with, and what follows it
    foreach ($phrase in @($Phrases | Where-Object { $_ } | Sort-Object { -$_.Length })) {
        $match = [regex]::Match($Text, "(?i)^\s*$(ConvertTo-LambekPhrasePattern -Phrase $phrase)\s*")
        if ($match.Success) { return [pscustomobject]@{ Phrase = $phrase; Rest = $Text.Substring($match.Length).Trim() } }
    }
    return $null
}
