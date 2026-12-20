function Get-LambekSmallWord {
    # The small words of a language, as the router reads them: articles, pronouns, question words, negations.
    # They weigh as small words; every other word weighs as a word of its own
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Language
    )

    if ($null -eq $script:SmallWords) { $script:SmallWords = @{} }
    if ($script:SmallWords.ContainsKey($Language)) { return , $script:SmallWords[$Language] }
    $words = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    if ($Language -in (Get-LambekAvailableLanguage)) {
        $lexicon = Get-LambekLexicon -Language $Language
        # (its own words that say not, not those of every language the guards take: "no" is no small word of French; nor
        # a letter cut from a word, "n" of "n'aime", "t" of "don't": the router reads no word of one letter)
        $lists = @(@($lexicon.StopWords), @($lexicon.Interrogatives), @((Get-LambekLogicWord -Language $Language).Denials | Where-Object { $_.Length -gt 1 }))
        # (the words of a dialogue learned are not the router's: it was measured without them)
        if ($lexicon.Dialogue -and -not $lexicon.Dialogue['Learned']) {
            foreach ($name in 'Speakers', 'Addressee', 'Asked', 'Others', 'Articles', 'Determiners') { $lists += , @($lexicon.Dialogue[$name]) }
        }
        foreach ($list in $lists) {
            foreach ($phrase in $list) {
                foreach ($word in ("$phrase" -split '\s+')) { if ($word) { [void] $words.Add([LambekDictionary]::Normalize($word)) } }
            }
        }
    }
    $script:SmallWords[$Language] = $words
    return , $words
}
