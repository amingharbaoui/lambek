function Get-LambekCategoryLemma {
    param([string] $Word, [string] $Language, [switch] $Verb)

    # The base form of a word: of an adjective, else of a noun ("grises" is "gris", "hommes" is "homme"); or, for a verb,
    # the verb it is a form of ("volent" is "voler"), never "etre" or "avoir" (they are the sentence, not what it says)
    if ($null -eq $script:CategoryLemmas) { $script:CategoryLemmas = @{} }
    $key = "$Language|$([bool] $Verb)|$Word"
    if ($script:CategoryLemmas.ContainsKey($key)) { return $script:CategoryLemmas[$key] }
    $lemma = $null
    $dictionary = Get-LambekDictionary -Language $Language
    if ($dictionary -and $Word -match '^\p{L}+(?:-\p{L}+)*$') {
        $known = @($dictionary.Lemmas($Word, $Language))
        # (its joined letters written apart, as the dictionary may write a lemma: "oeil" for "oeil" written joined and
        # for "yeux", one kind)
        $plain = { param($entry) (ConvertTo-LambekNormalizedText -Text "$($entry.Lemma)").Replace([string] [char] 0x0153, 'oe').Replace([string] [char] 0x00E6, 'ae') }
        if ($Verb) {
            $not = @((Get-LambekCategoryVocabulary -Language $Language).Data['NotVerbs'])
            $found = @($known | Where-Object { $_.Pos -eq 'v' -and (& $plain $_) -notin $not } | Select-Object -First 1)
            if ($found.Count -gt 0) { $lemma = & $plain $found[0] }
        }
        else {
            $nouns = @($known | Where-Object { $_.Pos -eq 'n' })
            # (a participle is no adjective of a word that is a noun: "peuples" is "peuple", not "peuples" of "peupler",
            # met here only because accents are left out)
            $adjectives = @($known | Where-Object { $_.Pos -eq 'a' -and -not ($nouns.Count -gt 0 -and "$($_.Tag)".StartsWith('K')) })
            if ($adjectives.Count -gt 0) {
                # (the shortest: "grise" is a form of "gris" before it is a word of its own)
                $lemma = & $plain (@($adjectives | Sort-Object -Stable { "$($_.Lemma)".Length })[0])
            }
            elseif ($nouns.Count -gt 0) {
                $lemma = & $plain (@($nouns | Sort-Object -Stable { "$($_.Lemma)".Length })[0])
            }
        }
    }
    $script:CategoryLemmas[$key] = $lemma
    return $lemma
}
