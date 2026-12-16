function Resolve-LambekImagineCategory {
    param([pscustomobject] $Item, [string] $Supposed, [string] $Asked, [string] $Language)

    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $imagine = $data['Imagine']
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $known = @(Get-LambekCategoryKnown -Language $Language)
    $general = @($known | Where-Object { $_.Item.Kind -in 'all', 'no', 'some', 'somenot' })
    if ($general.Count -eq 0 -and $Item.Kind -notin 'all', 'no') { return $null }
    $atoms = @{}
    $premises = [System.Collections.Generic.List[object]]::new()
    foreach ($entry in $known) { $premises.Add($entry) }
    $statements = [System.Collections.Generic.List[LambekCategoryStatement]]::new()
    foreach ($entry in $premises) { $statements.Add((ConvertTo-LambekCategoryStatement -Item $entry.Item -Atoms $atoms)) }
    $hypothesis = ConvertTo-LambekCategoryStatement -Item $Item -Atoms $atoms

    # What contradicts what is imagined is set aside, a sentence at a time: one about someone before a rule
    $world = [System.Collections.Generic.List[LambekCategoryStatement]]::new($statements)
    $aside = [System.Collections.Generic.List[int]]::new()
    for ($round = 0; $round -le $premises.Count -and -not [LambekCategories]::Satisfiable([LambekCategoryStatement[]] (@($world) + @($hypothesis))); $round++) {
        $conflict = @([LambekCategories]::Smallest([LambekCategoryStatement[]] $world, $hypothesis))
        if ($conflict.Count -eq 0) { return $null }
        $about = @($conflict | Where-Object { $premises[$_].Item.Kind -in 'is', 'isnot', 'does', 'doesnot' })
        $pick = $(if ($about.Count -gt 0) { $about[-1] } else { $conflict[-1] })
        $world[$pick] = [LambekCategoryStatement]::new()
        $aside.Add($pick)
    }
    $imagined = [pscustomobject]@{ Fact = $null; Item = $Item }
    $worldPremises = @(for ($i = 0; $i -lt $premises.Count; $i++) { if ($i -notin $aside) { $premises[$i] } }) + @($imagined)
    $worldStatements = [LambekCategoryStatement[]] (@(for ($i = 0; $i -lt $premises.Count; $i++) { if ($i -notin $aside) { $statements[$i] } }) + @($hypothesis))
    $status = {
        param([object[]] $with, [LambekCategoryStatement[]] $clauses, $ask)
        $one = $ask.Individual.Key
        if ([LambekCategories]::Follows($clauses, (Get-LambekCategoryOpposite -Item $ask -Atoms $atoms -Individual $one))) { return 'yes' }
        if ([LambekCategories]::Follows($clauses, (Get-LambekCategoryOpposite -Item $ask -Atoms $atoms -Individual $one -No))) { return 'no' }
        $usual = Resolve-LambekCategoryUsual -Ask $ask -Premises $with -Statements $clauses -Atoms $atoms -Language $Language -Outcome
        if ($usual -in 'yes', 'no') { return "usual-$usual" }
        return 'unknown'
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(($imagine['Header'] -f $Supposed))
    if ($aside.Count -gt 0) {
        $lines.Add($imagine['SetAside'])
        foreach ($i in $aside) { $lines.Add("- $(Format-LambekFact -Fact $premises[$i].Fact -Language $Language -Register 'vous' -Bare)") }
    }

    if ($Asked) {
        # The question asked in that world: "est-ce qu'il volerait ?" is about the one imagined
        $question = Get-LambekImagineQuestion -Asked $Asked -Item $Item -Language $Language
        if (-not $question) { return $null }
        $state = & $status $worldPremises $worldStatements $question
        $sentence = { param($shape) Get-LambekImagineSentence -Item $question -Shape $shape -Language $Language }
        switch ($state) {
            'yes' { $lines.Add(($data['Yes'] -f (& $sentence 'is'))) }
            'no' { $lines.Add(($data['No'] -f (& $sentence 'isnot'))) }
            'usual-yes' { $lines.Add(($data['NormallyYes'] -f (& $sentence 'is'))) }
            'usual-no' { $lines.Add(($data['NormallyNo'] -f (& $sentence 'isnot'))) }
            default { $lines.Add(($imagine['Unknown'] -f ($say['Quote'] -f (& $sentence 'is')))) }
        }
        if ($state -in 'yes', 'no') {
            $opposite = Get-LambekCategoryOpposite -Item $question -Atoms $atoms -Individual $question.Individual.Key -No:($state -eq 'no')
            $support = @([LambekCategories]::Smallest($worldStatements, $opposite))
            $lines.Add($data['Because'])
            foreach ($i in $support) {
                if ($worldPremises[$i].Fact) { $lines.Add("- $(Format-LambekFact -Fact $worldPremises[$i].Fact -Language $Language -Register 'vous' -Bare)") }
                else { $lines.Add("- $Supposed $($imagine['Mark'])") }
            }
            # What the answer rests on: the things told it uses, and what is only imagined, kept apart (it was never told)
            $used = @($support | Where-Object { $worldPremises[$_].Fact })
            $lines.Add($imagine['Kept'])
            Set-LambekLastProof -Facts @($used | ForEach-Object { $worldPremises[$_].Fact }) `
                -Forms @($used | ForEach-Object { "category($(Get-LambekCategorySignature -Item $worldPremises[$_].Item))" }) `
                -Assumed @($support | Where-Object { -not $worldPremises[$_].Fact } | ForEach-Object { "category($(Get-LambekCategorySignature -Item $worldPremises[$_].Item))" }) `
                -Conclusion (Get-LambekCategoryConclusion -Item $question -Shape $(if ($state -eq 'yes') { 'is' } else { 'isnot' }))
            return ($lines -join "`n")
        }
        # (what is only supposed there, "normalement", says what it rests on too, and what is only imagined apart)
        if ($state -in 'usual-yes', 'usual-no') {
            $usual = Resolve-LambekCategoryUsual -Ask $question -Premises $worldPremises -Statements $worldStatements -Atoms $atoms -Language $Language
            if ($usual -and $usual.PSObject.Properties['Forms']) {
                $lines.Add($data['Assume'])
                foreach ($fact in @($usual.Facts)) { $lines.Add("- $(Format-LambekFact -Fact $fact -Language $Language -Register 'vous' -Bare)") }
                if ("category($(Get-LambekCategorySignature -Item $Item))" -in @($usual.Assumed)) { $lines.Add("- $Supposed $($imagine['Mark'])") }
                $lines.Add($imagine['Kept'])
                Set-LambekLastProof -Facts @($usual.Facts) -Forms @($usual.Forms) -Assumed @($usual.Assumed) -Conclusion (Get-LambekCategoryConclusion -Item $question -Shape $usual.Shape -Usual)
                return ($lines -join "`n")
            }
        }
        $lines.Add($imagine['Kept'])
        Set-LambekLastProof
        return ($lines -join "`n")
    }

    # What would change: for the one imagined (or everyone named, for a rule), each thing said of anyone
    $people = [System.Collections.Generic.List[object]]::new()
    if ($Item.Individual) { $people.Add($Item.Individual) }
    else { foreach ($entry in $premises) { $one = $entry.Item.Individual; if ($one -and @($people | Where-Object { $_.Key -eq $one.Key }).Count -eq 0) { $people.Add($one) } } }
    $changes = [System.Collections.Generic.List[string]]::new()
    $forms = Get-LambekCategoryForm -Items (@($premises | ForEach-Object { $_.Item }) + @($Item)) -Language $Language
    foreach ($person in $people) {
        $probe = [pscustomobject]@{ Kind = 'askis'; Quantifier = ''; Subject = $null; Individual = $person; Predicate = [pscustomobject]@{ Atoms = @() }; Verb = $false; Member = $false; Written = [pscustomobject]@{ Subject = $person.Written; Predicate = ''; Object = '' } }
        foreach ($candidate in @(Get-LambekCategoryCandidate -Ask $probe -Forms $forms -Language $Language)) {
            $ask = $candidate.Yes.PSObject.Copy()
            $ask.Kind = $(if ($ask.Verb) { 'askdoes' } else { 'askis' })
            if ($Item.Individual -and $person.Key -eq $Item.Individual.Key -and (($ask.Predicate.Atoms) -join '+') -eq (($Item.Predicate.Atoms) -join '+')) { continue }
            $before = & $status @($premises) ([LambekCategoryStatement[]] $statements) $ask
            $after = & $status $worldPremises $worldStatements $ask
            if ($before -eq $after) { continue }
            if ($after -eq 'unknown') {
                $now = Get-LambekCategorySentence -Item $ask -Shape 'is' -Language $Language
                $changes.Add((Get-LambekWhyElided -Text ($imagine['Lost'] -f $now) -Language $Language) + '.')
                continue
            }
            $shape = $(if ($after -in 'yes', 'usual-yes') { 'is' } else { 'isnot' })
            $said = Get-LambekImagineSentence -Item $ask -Shape $shape -Language $Language
            if (-not $said) { continue }
            if ($after.StartsWith('usual')) { $said = "$($imagine['Usual'])$said" }
            $changes.Add("- $said.")
        }
    }
    foreach ($line in $changes) { $lines.Add($line) }
    if ($changes.Count -eq 0) { $lines.Add($imagine['Nothing']) }
    $lines.Add($imagine['Kept'])
    Set-LambekLastProof
    return ($lines -join "`n")
}
