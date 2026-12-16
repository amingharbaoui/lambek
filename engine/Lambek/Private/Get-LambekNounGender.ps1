function Get-LambekNounGender {
    param([string] $Word, [string] $Lemma, [string] $Language)

    # The gender the dictionary of the language gives a noun (Wiktionary: "Passagier" is masculine), one only; nothing
    # when it gives none or several
    $dictionary = Get-LambekDictionary -Language $Language
    if (-not $dictionary) { return $null }
    # (as its keys are written, without accents, or in small letters only where they keep a letter: the German word for foot with its sharp s)
    $found = @($dictionary.Lemmas((ConvertTo-LambekNormalizedText -Text $Word), $Language))
    if ($found.Count -eq 0) { $found = @($dictionary.Lemmas($Word.ToLowerInvariant(), $Language)) }
    $genders = @($found |
            Where-Object { $_.Pos -eq 'n' -and (-not $Lemma -or (ConvertTo-LambekNormalizedText -Text "$($_.Lemma)") -eq (ConvertTo-LambekNormalizedText -Text $Lemma)) } |
            ForEach-Object { switch -Regex ("$($_.Tag)") { '(^|\.)MASC(\.|$)' { 'Masc' } '(^|\.)FEM(\.|$)' { 'Fem' } '(^|\.)NEUT(\.|$)' { 'Neut' } } } | Select-Object -Unique)
    if ($genders.Count -eq 1) { return $genders[0] }
    return $null
}
