function Resolve-LambekPlaceProblem {
    param([object[]] $Items, [string] $Language, [System.Collections.IDictionary] $Problems)

    $places = $Problems['Places']
    $store = Get-LambekProblemStore
    $all = @(@($store | Where-Object { $_.Kind -in 'setup', 'place' }) + @($Items | Where-Object { $_.Kind -ne 'placequestion' }))
    $questions = @($Items | Where-Object { $_.Kind -eq 'placequestion' })
    if ($questions.Count -gt 1) { return $null }
    $conditions = @($all | Where-Object { $_.Kind -eq 'place' })
    $setups = @($all | Where-Object { $_.Kind -eq 'setup' })
    if ($conditions.Count -eq 0 -and $setups.Count -eq 0) { return $null }
    # (one place told alone, "Paris est a cote de Versailles", is a thing told, not a problem)
    if ($setups.Count -eq 0 -and $questions.Count -eq 0 -and $conditions.Count -lt 2) { return $null }
    # Who is in the row: as told, else everyone named
    $people = [System.Collections.Generic.List[string]]::new()
    if ($setups.Count -gt 0) { foreach ($one in $setups[-1].People) { if (-not $people.Contains($one)) { $people.Add($one) } } }
    else {
        foreach ($condition in $conditions) { foreach ($one in @($condition.Relation.A, $condition.Relation.B, $condition.Relation.C)) { if ($one -and -not $people.Contains($one)) { $people.Add($one) } } }
        foreach ($question in $questions) { if ($question.PSObject.Properties['Name'] -and $question.Name -and -not $people.Contains($question.Name)) { $people.Add($question.Name) } }
    }
    if ($people.Count -lt 2 -or $people.Count -gt 8) { return $null }
    $made = @(foreach ($condition in $conditions) {
            $r = $condition.Relation
            foreach ($one in @($r.A, $r.B, $r.C)) { if ($one -and -not $people.Contains($one)) { return $null } }
            [LambekPlace]::Make($r.Kind, $r.A, $r.B, $r.C, [int] $r.Position, [bool] $r.Negated)
        })
    $separator = $places['Separator']
    $and = " $(@($places['And'])[0]) "
    $listed = { param([string[]] $order) $order -join $separator }
    $result = [LambekProblems]::Arrange([string[]] $people.ToArray(), [LambekPlace[]] $made, 6)
    foreach ($item in $Items) { if ($item.Kind -ne 'placequestion') { $store.Add($item) } }
    $lines = [System.Collections.Generic.List[string]]::new()
    if ($result.Count -eq 0) {
        $lines.Add($places['None'])
        foreach ($index in $result.Conflict) { $lines.Add("- $(Get-LambekProblemSaid -Item $conditions[$index] -Language $Language -Place)") }
        Set-LambekLastProof
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n") }
    }
    if ($questions.Count -eq 0) {
        $lines.Add((Format-LambekPlural -Template $places['Noted'] -Language $Language -Values @([int] $result.Count, [int] $result.Tried)))
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n") }
    }
    $question = $questions[0]
    # What the question asks, in each order kept: the same in all of them, or it cannot be known
    $answerOf = {
        param([string[]] $order)
        switch ($question.Ask) {
            'order' { return (& $listed $order) }
            'where' { return [string] ([array]::IndexOf($order, $question.Name) + 1) }
            'who' {
                $at = [System.Collections.Generic.Dictionary[string, int]]::new()
                for ($i = 0; $i -lt $order.Length; $i++) { $at[$order[$i]] = $i }
                $r = $question.Relation
                $found = @(foreach ($one in $order) {
                        if ($one -eq $r.B -or $one -eq $r.C) { continue }
                        $test = [LambekPlace]::Make($r.Kind, $one, $r.B, $r.C, [int] $r.Position, $false)
                        if ($test.Holds($at, $order.Length)) { $one }
                    })
                return ($found -join $and)
            }
        }
    }
    # (every order is looked at, not only the ones kept to be shown)
    $every = [LambekProblems]::Arrange([string[]] $people.ToArray(), [LambekPlace[]] $made, 40320)
    $answers = @($every.Orders | ForEach-Object { & $answerOf $_ } | Select-Object -Unique)
    $proof = @($conditions | ForEach-Object { Get-LambekProblemSaid -Item $_ -Language $Language -Place })
    if ($answers.Count -eq 1 -and $answers[0]) {
        switch ($question.Ask) {
            'order' { $lines.Add(($places['Order1'] -f $answers[0])) }
            'where' { $lines.Add(($places['Where1'] -f $question.Name, $answers[0], $people.Count)) }
            'who' { $lines.Add(($places['Who1'] -f $answers[0])) }
        }
        if ($result.Count -eq 1) {
            if ($question.Ask -eq 'order') { $lines.Add(($places['OnlyOrder'] -f $result.Tried)) }
            else { $lines.Add(($places['Only'] -f (& $listed $result.Orders[0]), $result.Tried)) }
        }
        else { $lines.Add(($places['Always'] -f $result.Count)) }
        Set-LambekLastProof -Said $proof -Calculation (@($every.Orders | ForEach-Object { & $listed $_ }) -join ' ; ')
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n") }
    }
    $lines.Add(($places['Several'] -f $result.Count))
    foreach ($order in $result.Orders) { $lines.Add("- $(& $listed $order)") }
    $lines.Add($places['More'])
    Set-LambekLastProof
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n") }
}
