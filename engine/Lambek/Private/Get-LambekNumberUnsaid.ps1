function Get-LambekNumberUnsaid {
    # The word a slip was as near to as the word it was corrected to, the same word of the treebanks of the language in
    # another number ("fils": "file", and "files"); nothing when there is none
    param([string] $Token, [string] $Word, [string] $Language)

    $model = Get-LambekFormModel -Language $Language
    if (-not $model -or -not $Token -or -not $Word) { return $null }
    $one = @($model.ReadText($Word))
    if ($one.Count -ne 1) { return $null }
    $number = [regex]::Match("$($one[0].Feats)", '(?<=^|\|)Number=\w+').Value
    if (-not $number) { return $null }
    foreach ($candidate in @(Get-LambekSpellingCandidate -Token $Token -Language $Language)) {
        if ($candidate.Word -eq $Word) { continue }
        $two = @($model.ReadText($candidate.Word))
        if ($two.Count -ne 1 -or "$($two[0].Lemma)" -ne "$($one[0].Lemma)" -or "$($two[0].Upos)" -ne "$($one[0].Upos)") { continue }
        $other = [regex]::Match("$($two[0].Feats)", '(?<=^|\|)Number=\w+').Value
        if ($other -and $other -ne $number) { return $candidate.Word }
    }
    return $null
}
