function Resolve-LambekQuantityProblem {
    param([object[]] $Items, [string] $Language, [System.Collections.IDictionary] $Problems)

    $lexicon = Get-LambekLexicon -Language $Language
    $say = $lexicon.Dialogue.Say
    $store = Get-LambekProblemStore
    $relations = @($Items | Where-Object { $_.Kind -in 'difference', 'ratio', 'sum' })
    $questions = @($Items | Where-Object { $_.Kind -eq 'question' })
    $kept = @($store | Where-Object { $_.Kind -in 'difference', 'ratio', 'sum', 'value' })
    # Nothing that links two quantities, here or before: a number told or asked is for the rest of Lambek
    if ($relations.Count -eq 0 -and @($kept | Where-Object { $_.Kind -ne 'value' }).Count -eq 0) { return $null }
    if ($questions.Count -gt 1) { return $null }
    # Told without a question: kept, and said back
    if ($questions.Count -eq 0) {
        $said = foreach ($item in $Items) { $store.Add($item); Get-LambekProblemSaid -Item $item -Language $Language }
        return [pscustomobject]@{ Language = $Language; Reply = ($say['Noted'] -f (@($said) -join ' ')) }
    }
    $question = $questions[0]
    $all = @($kept) + @($Items | Where-Object { $_.Kind -ne 'question' })

    # The quantities: one for each one who has and each thing had
    $names = [ordered]@{}
    $noun = $question.NounKey
    $add = { param($holder, $key) $name = "$($holder.Key)|$key"; if (-not $names.Contains($name)) { $names[$name] = $holder }; $name }
    foreach ($item in $all) {
        if ($item.NounKey -ne $noun) { continue }
        if ($item.Kind -eq 'sum') { foreach ($holder in @($item.Holders)) { if ($holder.Key -ne 'all') { [void] (& $add $holder $noun) } } }
        else {
            [void] (& $add $item.Holder $noun)
            if ($item.PSObject.Properties['Other'] -and $item.Other) { [void] (& $add $item.Other $noun) }
        }
    }
    $asked = $question.Asked
    $askedHolders = @()
    if ($asked.Holder -eq 'all' -or ($asked.Total -and -not $asked.Direction)) { $askedHolders = @($names.Keys) }
    else {
        $one = $(if ($asked.Holder -eq 'speaker') { Get-LambekProblemHolder -Written '' -Language $Language -Speaker } else { Get-LambekProblemHolder -Written "$($asked.Name)" -Language $Language })
        if (-not $one -or $one.Key -eq 'all') { return $null }
        $askedHolders = @(& $add $one $noun)
        if ($asked.Direction) {
            $two = Get-LambekProblemHolder -Written "$($asked.Compare)" -Language $Language
            if (-not $two) { return $null }
            $askedHolders += & $add $two $noun
        }
    }
    if ($names.Count -lt 1) { return $null }

    # The numbers told before, as things told ("j'ai 3 chats"), for the quantities of the problem: the last one of each
    $told = @(@((Get-LambekToldJournal).ToArray()) + @((Get-LambekTold).ToArray()))
    $toldUsed = [ordered]@{}
    foreach ($fact in $told) {
        if ($fact.PSObject.Properties['Condition'] -and $fact.Condition) { continue }
        if ("$($fact.Language)" -ne $Language -or -not $fact.Text) { continue }
        $holding = Read-LambekHolding -Sentence "$($fact.Text)" -Language $Language
        if (-not $holding -or $holding.NounKey -ne $noun) { continue }
        $name = "$($holding.Holder.Key)|$noun"
        if ($names.Contains($name)) { $toldUsed[$name] = [pscustomobject]@{ Fact = $fact; Number = $holding.Number } }
    }

    # The equations, each with how it is shown
    $shown = @{}
    foreach ($name in $names.Keys) { $shown[$name] = Get-LambekProblemShown -Holder $names[$name] -Language $Language }
    $equations = [System.Collections.Generic.List[object]]::new()
    $one = [LambekRational]::One
    $minusOne = [LambekRational]::new(-1, 1)
    $make = { param([string[]] $n, [object[]] $c, $k, [string] $show, [string[]] $parts) [pscustomobject]@{ Equation = [LambekProblemEquation]::Make($n, [LambekRational[]] $c, $k); Show = $show; Parts = $parts } }
    $num = { param($q) Format-LambekNumber -Number $q.Exact() -Language $Language }
    $valued = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($item in $all) { if ($item.Kind -eq 'value' -and $item.NounKey -eq $noun) { [void] $valued.Add("$($item.Holder.Key)|$noun") } }
    foreach ($name in $toldUsed.Keys) {
        if ($valued.Contains($name)) { continue }
        $equations.Add((& $make @($name) @($one) $toldUsed[$name].Number "{0} = $(& $num $toldUsed[$name].Number)" @($name)))
    }
    foreach ($item in $all) {
        if ($item.NounKey -ne $noun) { continue }
        switch ($item.Kind) {
            'value' {
                $a = "$($item.Holder.Key)|$noun"
                $equations.Add((& $make @($a) @($one) $item.Number "{0} = $(& $num $item.Number)" @($a)))
            }
            'difference' {
                $a = "$($item.Holder.Key)|$noun"; $b = "$($item.Other.Key)|$noun"
                $sign = $(if ($item.Fewer) { '-' } else { '+' })
                $constant = $(if ($item.Fewer) { [LambekRational]::Zero - $item.Number } else { $item.Number })
                $equations.Add((& $make @($a, $b) @($one, $minusOne) $constant "{0} = {1} $sign $(& $num $item.Number)" @($a, $b)))
            }
            'ratio' {
                $a = "$($item.Holder.Key)|$noun"; $b = "$($item.Other.Key)|$noun"
                $times = [char] 0x00D7
                if ($item.Fewer) { $equations.Add((& $make @($b, $a) @($one, ([LambekRational]::Zero - $item.Number)) ([LambekRational]::Zero) "{0} = $(& $num $item.Number) $times {1}" @($b, $a))) }
                else { $equations.Add((& $make @($a, $b) @($one, ([LambekRational]::Zero - $item.Number)) ([LambekRational]::Zero) "{0} = $(& $num $item.Number) $times {1}" @($a, $b))) }
            }
            'sum' {
                $members = @(if (@($item.Holders | Where-Object { $_.Key -eq 'all' }).Count -gt 0) { @($names.Keys) } else { @($item.Holders | ForEach-Object { "$($_.Key)|$noun" }) })
                if ($members.Count -lt 2) { return $null }
                $places = @(for ($k = 0; $k -lt $members.Count; $k++) { "{$k}" })
                $equations.Add((& $make $members @($members | ForEach-Object { $one }) $item.Number "$($places -join ' + ') = $(& $num $item.Number)" $members))
            }
        }
    }
    if ($equations.Count -eq 0) { return $null }
    $solution = [LambekProblems]::Solve([LambekProblemEquation[]] @($equations | ForEach-Object { $_.Equation }))

    $render = { param($eq, $values) $eq.Show -f @($eq.Parts | ForEach-Object { if ($values) { & $num $values[$_] } else { $shown[$_] } }) }
    $lines = [System.Collections.Generic.List[string]]::new()
    $said = @(foreach ($item in @($all | Where-Object { $_.NounKey -eq $noun })) { Get-LambekProblemSaid -Item $item -Language $Language })
    foreach ($item in $Items) { if ($item.Kind -ne 'question') { $store.Add($item) } }
    if ($solution.Kind -eq 'none') {
        $lines.Add($Problems['Contradiction'])
        foreach ($index in $solution.Conflict) { $lines.Add("- $(& $render $equations[$index] $null)") }
        Set-LambekLastProof
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n") }
    }
    $missing = @($askedHolders | Where-Object { -not $solution.Values.ContainsKey($_) })
    $equationLines = @($equations | ForEach-Object { "- $(& $render $_ $null)" })
    if ($missing.Count -gt 0) {
        $lines.Add(($Problems['Missing'] -f $shown[$missing[0]]))
        $lines.Add($Problems['Equations'])
        foreach ($line in $equationLines) { $lines.Add($line) }
        Set-LambekLastProof
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n") }
    }

    # The answer, as a sentence of the user's own turned to the other side, then the others found on the way
    $sentence = {
        param($name)
        $holder = $names[$name]
        $value = & $num $solution.Values[$name]
        $says = $Problems['Says']
        if ($Problems['AgeSays'] -and $noun -eq (Get-LambekProblemNoun -Noun "$($Problems['Age'])" -Language $Language)) { $says = $Problems['AgeSays'] }
        $form = $(if ($holder.Key -eq 'speaker') { $says['speaker'] } else { $says['other'] })
        $nounSaid = $question.Asked.Noun
        $mine = $form -f $holder.Written, $value, $nounSaid
        $turned = ConvertTo-LambekOtherSide -Text $mine -Language $Language -Register 'vous'
        if ($turned) { return $turned }
        return "$($shown[$name]) : $value $nounSaid."
    }
    if ($asked.Direction) {
        $difference = $solution.Values[$askedHolders[0]] - $solution.Values[$askedHolders[1]]
        $size = $(if ($difference.CompareTo([LambekRational]::Zero) -lt 0) { [LambekRational]::Zero - $difference } else { $difference })
        $template = $(if ($difference.IsZero) { 'CountSame' } elseif ($difference.CompareTo([LambekRational]::Zero) -gt 0) { 'CountMore' } else { 'CountFewer' })
        $first = $say[$template] -f (& $num $size), $asked.Noun
        $lines.Add($first.Substring(0, 1).ToUpperInvariant() + $first.Substring(1))
    }
    elseif ($askedHolders.Count -gt 1) {
        $total = [LambekRational]::Zero
        foreach ($name in $askedHolders) { $total = $total + $solution.Values[$name] }
        $lines.Add(($say['CountTotal'] -f (& $num $total), $asked.Noun))
    }
    else { $lines.Add((& $sentence $askedHolders[0])) }
    foreach ($name in $names.Keys) {
        if ($name -in $askedHolders -or -not $solution.Values.ContainsKey($name)) { continue }
        $lines.Add((($Problems['Also'] -f (Format-LambekInline -Text (& $sentence $name) -Language $Language)) + '.'))
    }
    $lines.Add($Problems['Equations'])
    foreach ($line in $equationLines) { $lines.Add($line) }
    # Every value put back in every equation: what is said is checked, not believed
    $mark = [char] 0x2713
    $checks = foreach ($eq in $equations) {
        if (-not $eq.Equation.Holds($solution.Values)) { throw "A value found does not keep the equation $(& $render $eq $null)." }
        # (a value given is not checked against itself)
        if (@($eq.Parts).Count -gt 1) { "$(& $render $eq $solution.Values) $mark" }
    }
    $lines.Add(($Problems['Check'] -f (@($checks) -join ' ; ')))
    foreach ($name in $askedHolders) {
        $value = $solution.Values[$name]
        if (-not $value.IsInteger -and $noun -ne (Get-LambekProblemNoun -Noun "$($Problems['Age'])" -Language $Language)) { $lines.Add(($Problems['NotWhole'] -f (& $num $value))) }
        elseif ($value.CompareTo([LambekRational]::Zero) -lt 0) { $lines.Add(($Problems['Negative'] -f (& $num $value))) }
    }
    $facts = @($toldUsed.Values | ForEach-Object { $_.Fact })
    Set-LambekLastProof -Facts $facts -Said $said -Calculation (@($equations | ForEach-Object { & $render $_ $null }) -join ' ; ')
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n") }
}
