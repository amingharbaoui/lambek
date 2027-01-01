function Get-LambekToldAnswer {
    [CmdletBinding()]
    param(
        # What is asked: the actions the verb names, the values given, who, when
        [Parameter(Mandatory)]
        [pscustomobject] $Asked,

        [Parameter(Mandatory)]
        [string] $Language,

        [string] $Register = 'vous'
    )

    # The answer to a question about what was told: the things told that agree with every word of the question,
    # and what follows from them by the rules told. It never says more than that, and says so when nothing was told
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    if ($Asked.PSObject.Properties['Forget'] -and $Asked.Forget) { return $say['Forgotten'] }
    # "pourquoi ?": what the last answer rested on
    if ($Asked.PSObject.Properties['Kind'] -and $Asked.Kind -eq 'why') { return Get-LambekWhyAnswer -Language $Language -Register $Register }
    $told = @((Get-LambekTold).ToArray())
    # What was told before this conversation comes from the journal; what is in both is said once, and what a later
    # thing told took back is not said ("non, ma soeur habite a Paris")
    $here = @($told | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
    $before = @((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $here -and -not ($_.PSObject.Properties['Replaced'] -and $_.Replaced) })
    # Lines of the journal changed outside Lambek are never used, and it is said
    $doubt = ''
    if ($script:ToldDoubt -gt 0) { $doubt = "`n$(Format-LambekPlural -Template $say['Doubt'] -Language $Language -Values @([int] $script:ToldDoubt))" }
    # A question about anything: what nobody told is not known, and it is said so
    $anything = -not $Asked.All -and @($Asked.Actions | Where-Object { "$_".StartsWith('verb:') }).Count -gt 0
    if ($Asked.PSObject.Properties['Kind'] -and $Asked.Kind -eq 'count') { $anything = $true }
    Set-LambekLastProof
    if ($told.Count + $before.Count -eq 0) { return "$($say[$(if ($anything) { 'NotKnown' } else { 'NothingTold' })])$doubt" }
    # Everything held, and what follows from it by the rules told
    $all = @(Get-LambekDeduced -Facts (@($told) + @($before)))
    # "combien de chats avons-nous ?": counted and added up from what was told
    if ($Asked.PSObject.Properties['Kind'] -and $Asked.Kind -eq 'count') {
        $counted = Get-LambekCountAnswer -Asked $Asked -Facts (@($before) + @($all | Where-Object { $before -notcontains $_ })) -Language $Language -Register $Register
        if ($counted) { return "$counted$doubt" }
        return "$($say['NotKnown'])$doubt"
    }
    # The question is a rule of the logic, and everything held its facts: the answers are what the logic proves.
    # What was told here, what was told before, and what Lambek deduced from them are said apart
    $proved = @(Find-LambekTold -Asked $Asked -Facts $all)
    $isDeduced = { param($fact) [bool] ($fact.PSObject.Properties['Deduced'] -and $fact.Deduced) }
    $found = @($proved | Where-Object { -not (& $isDeduced $_.Fact) -and $told -contains $_.Fact })
    $older = @($proved | Where-Object { -not (& $isDeduced $_.Fact) -and $told -notcontains $_.Fact })
    $deduced = @($proved | Where-Object { & $isDeduced $_.Fact })
    if ($proved.Count -eq 0) {
        # Nothing held says it, but a rule told would: it is said on what condition
        $only = Get-LambekOnlyIf -Asked $Asked -Facts $all -Language $Language -Register $Register
        if ($only) { return "$only$doubt" }
        return "$($say[$(if ($anything) { 'NotKnown' } else { 'NotTold' })])$doubt"
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    # Answers that say the opposite of each other: both are kept and it is said first
    $answered = @($proved | ForEach-Object { $_.Fact })
    $disagree = @($proved | Where-Object { @(Get-LambekContrary -Fact $_.Fact -Facts $answered).Count -gt 0 }).Count -gt 0
    if ($disagree) { $lines.Add($say['Contradicted']) }
    $reasonAsked = $Asked.PSObject.Properties['Wanted'] -and $Asked.Wanted -eq 'reason'
    $explain = {
        param($answer)
        $deduced = $answer.Fact.PSObject.Properties['Deduced'] -and $answer.Fact.Deduced
        # "why...": the reasons told with it, or that none was (a thing deduced has its own: what it was deduced with)
        if ($reasonAsked) {
            $reasons = @(Get-LambekReason -Fact $answer.Fact -Facts $all)
            foreach ($reason in $reasons) { $lines.Add("  $($say['BecauseOf'] -f (Format-LambekFact -Fact $reason -Language $Language -Register $Register))") }
            if ($reasons.Count -eq 0 -and -not $deduced) { $lines.Add("  $($say['NoReason'])") }
        }
        foreach ($other in @(Get-LambekContrary -Fact $answer.Fact -Facts $all | Where-Object { $answered -notcontains $_ })) { $lines.Add("  $($say['ButAlso'] -f (Format-LambekFact -Fact $other -Language $Language -Register $Register))") }
        # What it was deduced with is said: the answer can be checked
        foreach ($reason in $answer.Because) { $lines.Add("  $($say['Because'] -f (Format-LambekFact -Fact $reason -Language $Language -Register $Register -Bare))") }
    }
    if ($found.Count -gt 0) {
        if (-not $disagree) { $lines.Add($say['Recalled']) }
        foreach ($answer in $found) {
            $lines.Add("- $(Format-LambekFact -Fact $answer.Fact -Language $Language -Register $Register)")
            & $explain $answer
        }
    }
    if ($older.Count -gt 0) {
        $lines.Add($say['RecalledBefore'])
        foreach ($answer in $older) {
            $lines.Add("- $($say['OnDay'] -f (Format-LambekDay -Day ([datetime] $answer.Fact.Told) -Language $Language), (Format-LambekFact -Fact $answer.Fact -Language $Language -Register $Register -Undated))")
            & $explain $answer
        }
    }
    if ($deduced.Count -gt 0) {
        $lines.Add($say['Deduced'])
        foreach ($answer in $deduced) {
            $lines.Add("- $(Format-LambekFact -Fact $answer.Fact -Language $Language -Register $Register)")
            & $explain $answer
        }
    }
    # What this answer rests on, for a "pourquoi ?" after it: what was told, and what the deductions used
    $used = [System.Collections.Generic.List[object]]::new()
    foreach ($answer in @($found) + @($older) + @($deduced)) {
        foreach ($item in @(Get-LambekProofLeaf -Fact $answer.Fact) + @($answer.Because)) { if (-not $used.Contains($item)) { $used.Add($item) } }
    }
    # (and what it says: each thing answered, in the shape it is held in, "habiter(agent(...), place(lyon))|")
    $said = @(@($found) + @($older) + @($deduced) | ForEach-Object { Get-LambekFactCore -Fact $_.Fact } | Where-Object { $_ })
    Set-LambekLastProof -Facts $used.ToArray() -Conclusion $said
    return "$($lines -join "`n")$doubt"
}
