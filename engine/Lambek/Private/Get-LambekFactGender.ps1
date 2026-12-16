function Get-LambekFactGender {
    # The gender and number of a name or a noun as the treebanks used it ("Maroc": Masc, "Belgique": Fem,
    # "Etats-Unis": Plur), from the forms it was seen with; nothing when it was never seen. A few words take another
    # gender when they name a currency or the like (Facts.Genders: "livre")
    param([string] $Word, [string] $Language, [hashtable] $Facts)

    if ($Facts.Contains('Genders') -and $Facts['Genders'] -and $Facts['Genders'].Contains($Word.ToLowerInvariant())) { return "$($Facts['Genders'][$Word.ToLowerInvariant()])" }
    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $null }
    if ($null -eq $script:FactGenders) { $script:FactGenders = @{} }
    $key = "$Language|$Word"
    if ($script:FactGenders.ContainsKey($key)) { return $script:FactGenders[$key] }
    # (the gender from every form seen; plural only for a name never seen in the singular: "Etats-Unis")
    $counts = @{ Masc = 0; Fem = 0; Sing = 0; Plur = 0 }
    $lemma = $Word.ToLowerInvariant()
    foreach ($upos in 'PROPN', 'NOUN') {
        foreach ($feats in @('Gender=Masc|Number=Sing', 'Gender=Fem|Number=Sing', 'Gender=Masc|Number=Plur', 'Gender=Fem|Number=Plur', 'Number=Plur', 'Number=Sing', 'Gender=Masc', 'Gender=Fem')) {
            $forms = $null
            if (-not $model.Paradigms.TryGetValue("$upos`t$lemma`t$feats", [ref] $forms)) { continue }
            $seen = 0
            foreach ($count in $forms.Values) { $seen += $count }
            if ($feats -match 'Gender=Masc') { $counts.Masc += $seen }
            if ($feats -match 'Gender=Fem') { $counts.Fem += $seen }
            if ($feats -match 'Number=Plur') { $counts.Plur += $seen }
            if ($feats -match 'Number=Sing') { $counts.Sing += $seen }
        }
    }
    $gender = $null
    if ($counts.Plur -gt 0 -and $counts.Sing -eq 0) { $gender = 'Plur' }
    elseif ($counts.Masc -gt 0 -and $counts.Masc -ge 0.75 * ($counts.Masc + $counts.Fem)) { $gender = 'Masc' }
    elseif ($counts.Fem -gt 0 -and $counts.Fem -ge 0.75 * ($counts.Masc + $counts.Fem)) { $gender = 'Fem' }
    $script:FactGenders[$key] = $gender
    return $gender
}
