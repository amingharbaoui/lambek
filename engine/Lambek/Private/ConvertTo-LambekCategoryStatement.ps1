function ConvertTo-LambekCategoryStatement {
    param([pscustomobject] $Item, [hashtable] $Atoms)

    # A sentence as clauses (see Category.cs): every one of a kind, one named, or one imagined for "certains".
    # What someone believes, or does not, says nothing of what is so: no clause
    if ($Item.Kind -in 'believe', 'notbelieve', 'askbelieve') { return [LambekCategoryStatement]::new() }
    $table = $Atoms
    $index = { param($atom) if (-not $table.ContainsKey($atom)) { $table[$atom] = $table.Count + 1 }; [int] $table[$atom] }
    $s = @(); if ($Item.Subject) { $s = @($Item.Subject.Atoms | ForEach-Object { & $index $_ }) }
    $notS = @($s | ForEach-Object { - $_ })
    $p = ConvertTo-LambekCategoryClause -Atoms @($Item.Predicate.Atoms) -Index $index
    $notP = ConvertTo-LambekCategoryClause -Atoms @($Item.Predicate.Atoms) -Index $index -Not
    $statement = [LambekCategoryStatement]::new()
    # (a rule that holds "normalement" is no clause: it is used only where nothing told says otherwise)
    if ($Item.PSObject.Properties['Default'] -and $Item.Default) { return $statement }
    switch ($Item.Kind) {
        'all' { foreach ($clause in $p) { $statement.AddEvery([int[]] (@($notS) + @($clause))) } }
        'no' { foreach ($clause in $notP) { $statement.AddEvery([int[]] (@($notS) + @($clause))) } }
        'some' { $w = $statement.AddWitness(); foreach ($atom in $s) { $statement.AddToWitness($w, [int[]] @($atom)) }; foreach ($clause in $p) { $statement.AddToWitness($w, $clause) } }
        'somenot' { $w = $statement.AddWitness(); foreach ($atom in $s) { $statement.AddToWitness($w, [int[]] @($atom)) }; foreach ($clause in $notP) { $statement.AddToWitness($w, $clause) } }
        { $_ -in 'is', 'does' } { foreach ($clause in $p) { $statement.AddNamed($Item.Individual.Key, $clause) } }
        { $_ -in 'isnot', 'doesnot' } { foreach ($clause in $notP) { $statement.AddNamed($Item.Individual.Key, $clause) } }
        { $_ -in 'if', 'or' } {
            # Not the condition, or what follows from it: each clause of the one with each clause of the other; about one
            # named, a clause of that one; about two, a clause that ties them. One of two things told ("Rex est un chien
            # ou Max est un chat") is the same with the first part as it was told
            $pair = $(if ($Item.Kind -eq 'if') { @([pscustomobject]@{ Item = $Item.If; Not = $true }, [pscustomobject]@{ Item = $Item.Then; Not = $false }) } else { @([pscustomobject]@{ Item = $Item.Either[0]; Not = $false }, [pscustomobject]@{ Item = $Item.Either[1]; Not = $false }) })
            $sides = foreach ($side in $pair) {
                $negated = $side.Item.Kind -in 'isnot', 'doesnot'
                $clauses = ConvertTo-LambekCategoryClause -Atoms @($side.Item.Predicate.Atoms) -Index $index -Not:($side.Not -ne $negated)
                , [pscustomobject]@{ Key = $side.Item.Individual.Key; Clauses = $clauses }
            }
            foreach ($a in $sides[0].Clauses) {
                foreach ($b in $sides[1].Clauses) {
                    if ($sides[0].Key -eq $sides[1].Key) { $statement.AddNamed($sides[0].Key, [int[]] (@($a) + @($b) | Select-Object -Unique)) }
                    else {
                        $names = [string[]] (@(@($a) | ForEach-Object { $sides[0].Key }) + @(@($b) | ForEach-Object { $sides[1].Key }))
                        $statement.AddLinked($names, [int[]] (@($a) + @($b)))
                    }
                }
            }
        }
    }
    return $statement
}
