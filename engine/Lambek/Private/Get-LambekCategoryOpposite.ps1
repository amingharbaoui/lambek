function Get-LambekCategoryOpposite {
    param([pscustomobject] $Item, [hashtable] $Atoms, [string] $Individual, [switch] $No)

    # What would make the answer wrong, as clauses: for "yes", that it does not hold; for "no", that it does.
    # "Minou est-il noir ?": yes when Minou not noir cannot be; no when Minou noir cannot be
    $table = $Atoms
    $index = { param($atom) if (-not $table.ContainsKey($atom)) { $table[$atom] = $table.Count + 1 }; [int] $table[$atom] }
    $s = @(); if ($Item.Subject) { $s = @($Item.Subject.Atoms | ForEach-Object { & $index $_ }) }
    $notS = @($s | ForEach-Object { - $_ })
    $p = ConvertTo-LambekCategoryClause -Atoms @($Item.Predicate.Atoms) -Index $index
    $notP = ConvertTo-LambekCategoryClause -Atoms @($Item.Predicate.Atoms) -Index $index -Not
    $o = [LambekCategoryStatement]::new()
    $witness = { param([int[]] $units, [object[]] $clauses) $w = $o.AddWitness(); foreach ($atom in $units) { $o.AddToWitness($w, [int[]] @($atom)) }; foreach ($clause in $clauses) { $o.AddToWitness($w, [int[]] $clause) } }
    $every = { param([object[]] $clauses) foreach ($clause in $clauses) { $o.AddEvery([int[]] (@($notS) + @($clause))) } }
    $kind = $Item.Kind
    if ($kind -in 'askis', 'askdoes', 'askwho', 'askwhonot') {
        # (each clause whole: one of several kinds asked is one clause, never one for each)
        $clauses = $notP
        if ($No) { $clauses = $p }
        foreach ($clause in $clauses) { $o.AddNamed($Individual, [int[]] $clause) }
    }
    elseif ($kind -eq 'askall') {
        if ($No) { & $every $p } else { & $witness $s $notP }
    }
    elseif ($kind -eq 'asksome') {
        if ($No) { & $witness $s $p } else { & $every $notP }
    }
    elseif ($kind -eq 'asksomenot') {
        if ($No) { & $witness $s $notP } else { & $every $p }
    }
    elseif ($kind -eq 'askno') {
        if ($No) { & $every $notP } else { & $witness $s $p }
    }
    return $o
}
