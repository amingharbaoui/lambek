function Test-LambekAgreement {
    param([string] $Phrase, [string[]] $Wanted, [string] $Language)

    # Gender, number and kind of a noun phrase against what the pronoun wants ("f s person", "n s thing", "x p any")
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $dictionary = Get-LambekDictionary -Language $Language
    $words = @((ConvertTo-LambekNormalizedText -Text $Phrase) -split '[^\p{L}\p{N}]+' | Where-Object { $_ })
    if ($words.Count -eq 0) { return $false }
    $head = $words[-1]
    $written = @([regex]::Matches($Phrase, '[\p{L}\p{N}]+') | ForEach-Object { $_.Value })
    $name = $written.Count -gt 0 -and $written[-1] -cmatch '^\p{Lu}'

    # Number: a plural article, or a noun that is not its own lemma
    $plural = @($words | Where-Object { $_ -in @($general['PluralDeterminers']) }).Count -gt 0
    if (-not $plural -and -not $name -and $dictionary) {
        $nouns = @($dictionary.Lemmas($head, $Language) | Where-Object { $_.Pos -eq 'n' })
        if ($nouns.Count -gt 0 -and @($nouns | Where-Object { $_.Lemma -eq $head }).Count -eq 0) { $plural = $true }
        if (@($nouns | Where-Object { "$($_.Tag)" -match 'p$' }).Count -gt 0 -and @($nouns | Where-Object { "$($_.Tag)" -match 's$' }).Count -eq 0) { $plural = $true }
    }
    $number = if ($plural) { 'p' } else { 's' }
    if ($Wanted.Count -gt 1 -and $Wanted[1] -ne $number) { return $false }

    # Gender: the noun in the dictionary (Lefff), then its article ("mon amie" is feminine whatever "mon" says),
    # then whether it is a woman or a man (WordNet and WOLF)
    $gender = $null
    if (-not $name -and $dictionary) {
        $tags = @($dictionary.Lemmas($head, $Language) | Where-Object { $_.Pos -eq 'n' } | ForEach-Object { "$($_.Tag)" })
        if (@($tags | Where-Object { $_ -match '^f' }).Count -gt 0 -and @($tags | Where-Object { $_ -match '^m' }).Count -eq 0) { $gender = 'f' }
        elseif (@($tags | Where-Object { $_ -match '^m' }).Count -gt 0 -and @($tags | Where-Object { $_ -match '^f' }).Count -eq 0) { $gender = 'm' }
    }
    if (-not $gender) {
        foreach ($word in $words) {
            if ($general['Feminine'] -and $word -in @($general['Feminine'])) { $gender = 'f' }
            elseif ($general['Masculine'] -and $word -in @($general['Masculine'])) { $gender = 'm' }
        }
    }
    $kind = $null
    if ($Language -eq 'en' -and -not $name) { $kind = Get-LambekNounKind -Noun $head }
    # A name may be a person or a place ("Paul", "Paris"): it agrees with both
    if (-not $gender -and $kind -in 'female', 'male') { $gender = @{ female = 'f'; male = 'm' }[$kind] }
    if ($Wanted[0] -in 'f', 'm' -and $gender -and $gender -ne $Wanted[0]) { return $false }
    # "he", "she": a person or a name; "it": not a person
    if ($Wanted.Count -gt 2 -and $kind) {
        $person = $kind -in 'person', 'female', 'male'
        if ($Wanted[2] -eq 'person' -and -not $person) { return $false }
        if ($Wanted[2] -eq 'thing' -and $person) { return $false }
    }
    return $true
}
