function Get-LambekWhyCategory {
    param([string] $Statement, [string] $Language)

    # "pourquoi Minou est noir ?" with rules about every one: what it follows from, else what Minou would have to be
    $read = Read-LambekCategorySentence -Sentence $Statement -Language $Language
    if (-not $read -or $read.Kind -notin 'is', 'does' -or -not $read.Individual) { return $null }
    $quantified = 'all', 'no', 'some', 'somenot'
    $known = @(Get-LambekCategoryKnown -Language $Language)
    if (@($known | Where-Object { $_.Item.Kind -in $quantified -and -not ($_.Item.PSObject.Properties['Default'] -and $_.Item.Default) }).Count -eq 0) { return $null }
    $abduction = (Get-LambekLexicon -Language $Language).Dialogue['Abduction']
    # (what was told of it in so many words is not why it is so)
    $itself = Get-LambekCategorySignature -Item $read
    $premises = @($known | Where-Object { (Get-LambekCategorySignature -Item $_.Item) -cne $itself })
    $atoms = @{}
    $statements = [LambekCategoryStatement[]] @($premises | ForEach-Object { ConvertTo-LambekCategoryStatement -Item $_.Item -Atoms $atoms })
    if (-not [LambekCategories]::Satisfiable($statements)) { return $null }
    $ask = [pscustomobject]@{ Kind = $(if ($read.Kind -eq 'does') { 'askdoes' } else { 'askis' }); Quantifier = ''; Subject = $null; Individual = $read.Individual; Predicate = $read.Predicate; Verb = $read.Verb; Member = $read.Member; Written = $read.Written }
    $opposite = Get-LambekCategoryOpposite -Item $ask -Atoms $atoms -Individual $read.Individual.Key
    $listed = { param([int[]] $indices) @(foreach ($i in $indices) { "- $(Format-LambekFact -Fact $premises[$i].Fact -Language $Language -Register 'vous' -Bare)" }) }
    $lines = [System.Collections.Generic.List[string]]::new()
    $support = [LambekCategories]::Smallest($statements, $opposite)
    if ($null -ne $support) {
        $lines.Add($abduction['Deduced'])
        foreach ($line in & $listed $support) { $lines.Add($line) }
        Set-LambekLastProof -Facts @($support | ForEach-Object { $premises[$_].Fact })
        return ($lines -join "`n")
    }
    # What it would have to be, for what was told to give it: each kind a rule about every one starts from
    $forms = Get-LambekCategoryForm -Items (@($premises | ForEach-Object { $_.Item }) + @($ask)) -Language $Language
    $found = [System.Collections.Generic.List[object]]::new()
    $ruledOut = [System.Collections.Generic.List[object]]::new()
    foreach ($candidate in @(Get-LambekCategoryCandidate -Ask $ask -Forms $forms -Language $Language)) {
        if ((($candidate.Yes.Predicate.Atoms) -join '+') -eq (($read.Predicate.Atoms) -join '+')) { continue }
        $yes = ConvertTo-LambekCategoryStatement -Item $candidate.Yes -Atoms $atoms
        $with = [LambekCategoryStatement[]] (@($statements) + @($yes))
        if (-not [LambekCategories]::Follows($with, $opposite)) { continue }
        $rule = [LambekCategories]::Smallest($with, $opposite)
        if (-not [LambekCategories]::Satisfiable($with)) { $ruledOut.Add($candidate); continue }
        $found.Add([pscustomobject]@{ Candidate = $candidate; Rules = @($rule | Where-Object { $_ -lt $premises.Count }) })
    }
    if ($found.Count -eq 0) { return $null }
    $lines.Add(($abduction[$(if ($found.Count -eq 1) { 'PossibleOne' } else { 'PossibleMany' })] -f $found.Count))
    foreach ($entry in $found) {
        $because = Get-LambekCategorySentence -Item $entry.Candidate.Yes -Shape 'is' -Language $Language
        $rules = @($entry.Rules | ForEach-Object { (Format-LambekFact -Fact $premises[$_].Fact -Language $Language -Register 'vous' -Bare).TrimEnd('.') }) -join ' ; '
        $lines.Add((Get-LambekWhyElided -Text ($abduction['Maybe'] -f $because, $rules) -Language $Language))
    }
    foreach ($candidate in $ruledOut) {
        $because = Get-LambekCategorySentence -Item $candidate.Yes -Shape 'is' -Language $Language
        $lines.Add((Get-LambekWhyElided -Text ($abduction['Not'] -f $because) -Language $Language))
    }
    Set-LambekLastProof
    return ($lines -join "`n")
}
