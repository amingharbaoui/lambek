function Get-LambekContrarySource {
    param([string] $Word, [string] $Other, [string] $Language)

    # The sources that say two words are contraries: Wiktionary and the wordnet of the language, or, for a pair read
    # through English, Wiktionary and the English wordnet
    $learned = Get-LambekAntonym -Language $Language
    if ($learned.English -and $learned.Through.Contains("$Word`t$Other")) { return $learned.English }
    return $learned.Source
}
