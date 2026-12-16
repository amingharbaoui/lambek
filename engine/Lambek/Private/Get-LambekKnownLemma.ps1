function Get-LambekKnownLemma {
    param([string] $Token, [string] $Language, [pscustomobject] $Lexicon)

    # Only words: never a number, a tag or a name with digits
    if ($Token.Length -lt 3 -or $Token -notmatch '^\p{L}+$') { return $null }
    $dictionary = Get-LambekDictionary -Language $Language
    if (-not $dictionary) { return $null }

    # Verbs first (a command starts with one), then nouns, adjectives and adverbs; the lemma must be a word Lambek knows
    $order = @{ v = 0; n = 1; a = 2; r = 3 }
    $found = foreach ($lemma in $dictionary.Lemmas($Token, $Language)) {
        $word = $lemma.Lemma
        if ($word -eq $Token -or -not $Lexicon.Vocabulary.Contains($word)) { continue }
        if ($Lexicon.BaseForms.ContainsKey($word)) { $word = $Lexicon.BaseForms[$word] }
        $rank = 9
        if ($order.ContainsKey($lemma.Pos)) { $rank = $order[$lemma.Pos] }
        [pscustomobject]@{ Word = $word; Rank = $rank }
    }
    $best = @($found | Sort-Object Rank, @{ Expression = { $_.Word }; Descending = $false } | Select-Object -First 1)
    if ($best.Count -eq 0) { return $null }
    return $best[0].Word
}
