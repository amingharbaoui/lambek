function Select-LambekOtherOwner {
    param([object] $Model, [string] $Language, [string[]] $Yours, [string] $Feats)

    # The word that says the one spoken to has it, of the gender and number of the one it replaces: one learned for it
    # its treebanks saw so, else a form of the same lemma the dictionary of the language gives so (read once). Nothing
    # when there is none
    $gender = $(if ($Feats -match '\|Gender=(\w+)\|') { $Matches[1] } else { '' })
    $number = $(if ($Feats -match '\|Number=(\w+)\|') { $Matches[1] } else { '' })
    $fits = { param($with) (-not $gender -or "|$with|" -match "\|Gender=$gender\|") -and (-not $number -or "|$with|" -match "\|Number=$number\|") }
    $lemmas = [System.Collections.Generic.List[string]]::new()
    foreach ($word in $Yours) {
        $tags = $null
        if (-not $Model.Tags.TryGetValue($word, [ref] $tags) -or @($tags).Count -eq 0) { continue }
        if (@(@($tags) | Where-Object { "$_" -like 'DET|*' -and (& $fits $_) }).Count -gt 0) { return $word }
        $lemmas.Add(([string] $Model.LemmaFor($word, @($tags)[0])).ToLowerInvariant())
    }
    if (-not $Model.Lexicon -or $lemmas.Count -eq 0) { return $null }
    if ($null -eq $script:OtherOwners) { $script:OtherOwners = @{} }
    $key = "$Language|$($lemmas -join ',')|$gender|$number"
    if (-not $script:OtherOwners.ContainsKey($key)) {
        $found = $null
        foreach ($pair in $Model.Lexicon.Forms.GetEnumerator()) {
            foreach ($entry in @($pair.Value)) {
                if ("$($entry.Lemma)".ToLowerInvariant() -in $lemmas -and "$($entry.Upos)" -in 'DET', 'PRON' -and "|$($entry.Feats)|" -match '\|Gender=' -and (& $fits "$($entry.Feats)")) { $found = $pair.Key; break }
            }
            if ($found) { break }
        }
        $script:OtherOwners[$key] = $found
    }
    return $script:OtherOwners[$key]
}
