function Get-LambekWordGender {
    # The genders a word gives to who it names in a relation that goes both ways ("soeur": female, "spouse": both), as
    # Wikidata writes them; nothing when it is not known. What the answers to questions showed first (Data/Knowledge/
    # <language>.questions), then the gender of the word in the language, then the dictionaries: a word of the same
    # meaning as one that showed it, or of the opposite meaning ("sister", the opposite of "brother")
    param([Parameter(Mandatory)] [string] $Word, [Parameter(Mandatory)] [string] $Property, [Parameter(Mandatory)] [string] $Language)

    $female = 'Q6581072'
    $male = 'Q6581097'
    $forms = Get-LambekFormModel -Language $Language
    if (-not $forms) { return @() }
    # (read alone, a word may pass for a name or a verb: it is looked for as it is written, then by its base form)
    $noun = @($forms.ReadText($Word) | Where-Object { "$($_.Upos)" -notin 'ADP', 'DET', 'AUX', 'PRON', 'PUNCT', 'CCONJ', 'PART' })
    if ($noun.Count -ne 1) { return @() }
    $showed = {
        param([string] $Tongue, [string] $Key)
        $reader = Get-LambekQuestionReader -Language $Tongue
        if ($reader) { foreach ($side in 'R', 'L') { $id = "$Key`t$side+$Property"; if ($reader.Genders.ContainsKey($id)) { $reader.Genders[$id] } } }
    }
    $seen = @(& $showed $Language ([LambekFacts]::Plain("$($noun[0].Form)")) | Select-Object -Unique)
    if ($seen.Count -eq 0) { $seen = @(& $showed $Language ([LambekFacts]::Plain("$($noun[0].Lemma)")) | Select-Object -Unique) }
    if ($seen.Count -eq 1) { return $seen }
    if ("$($noun[0].Upos)" -eq 'NOUN' -and "$($noun[0].Feats)" -match 'Gender=(Fem|Masc)(\||$)') { return @($(if ($Matches[1] -eq 'Fem') { $female } else { $male })) }
    if ($seen.Count -gt 1) { return $seen }

    # The meanings of the English words that showed one gender, and their opposites
    $english = Get-LambekDictionary -Language 'en'
    $own = Get-LambekDictionary -Language $Language
    $reader = Get-LambekQuestionReader -Language 'en'
    if (-not $english -or -not $own -or -not $reader) { return @() }
    $of = @{}
    foreach ($id in @($reader.Genders.Keys)) {
        $key, $entry = $id -split "`t"
        if ($entry -notin "R+$Property", "L+$Property" -or $reader.Genders[$id].Count -ne 1) { continue }
        $gender = @($reader.Genders[$id])[0]
        if ($gender -notin $female, $male) { continue }
        foreach ($sense in $english.Senses($key, 'en', 'n')) {
            $of[$sense] = $gender
            foreach ($link in $english.Links($sense)) { if ("$link" -match '^anti:(\w+)$') { $of[$Matches[1]] = $(if ($gender -eq $male) { $female } else { $male }) } }
        }
    }
    $said = @(foreach ($sense in @("$($noun[0].Form)", "$($noun[0].Lemma)" | Select-Object -Unique | ForEach-Object { $own.Senses([LambekDictionary]::Normalize($_), $Language, 'n') })) { if ($of.ContainsKey($sense)) { $of[$sense] } })
    return @($said | Select-Object -Unique)
}
