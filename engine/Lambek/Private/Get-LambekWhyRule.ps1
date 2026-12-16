function Get-LambekWhyRule {
    param([string] $Statement, [string] $Language)

    # "pourquoi la route est mouillee ?" with rules told with "si": the rules that give it, each with its condition
    # held (then it is why), told false (then it is not why), or not told (then it may be why)
    try { $request = ConvertTo-LambekRequest -Text $Statement -Language $Language } catch { return $null }
    $reading = Get-LambekGeneralReading -Request $request
    if (-not $reading -or $reading.Kind -ne 'statement') { return $null }
    $observed = ConvertTo-LambekGeneralFact -Reading $reading -Request $request
    $held = @(Get-LambekWhyHeld)
    $rules = @($held | Where-Object { $_.PSObject.Properties['Condition'] -and $_.Condition })
    # (a sentence kept as a rule about every one, "les toits sont mouilles", is also the thing it says: read so here)
    $facts = @($held | Where-Object { -not ($_.PSObject.Properties['Condition'] -and $_.Condition) } | ForEach-Object { Get-LambekWhyFact -Fact $_ })
    # (only a thing told is explained here: what was deduced is said with what it was deduced from, elsewhere)
    if (@($facts | Where-Object { Test-LambekHold -Fact $_ -Condition $observed }).Count -eq 0) { return $null }
    $then = { param($rule) [pscustomobject]@{ Core = "$($rule.Then)"; Negated = [bool] ($rule.PSObject.Properties['Negated'] -and $rule.Negated) } }
    $giving = @($rules | Where-Object { Test-LambekHold -Fact $observed -Condition (& $then $_) })
    if ($giving.Count -eq 0) { return $null }
    $abduction = (Get-LambekLexicon -Language $Language).Dialogue['Abduction']
    $flip = { param($fact) [pscustomobject]@{ Core = "$($fact.Core)"; Negated = -not [bool] ($fact.PSObject.Properties['Negated'] -and $fact.Negated) } }
    $lines = [System.Collections.Generic.List[string]]::new()

    # Its condition held: that is why (said with the rule and the thing that made it hold)
    foreach ($rule in $giving) {
        $because = @($facts | Where-Object { Test-LambekHold -Fact $_ -Condition $rule.Condition } | Select-Object -First 1)
        if ($because.Count -eq 0) { continue }
        $lines.Add($abduction['Deduced'])
        $lines.Add("- $(Format-LambekFact -Fact $rule -Language $Language -Register 'vous' -Bare)")
        $lines.Add("- $(Format-LambekFact -Fact $because[0] -Language $Language -Register 'vous' -Bare)")
        Set-LambekLastProof -Facts @($rule, $because[0])
        return ($lines -join "`n")
    }

    # Else what may be why: each condition nothing told goes against, the one that would explain the most first
    $candidates = [System.Collections.Generic.List[object]]::new()
    $ruledOut = [System.Collections.Generic.List[object]]::new()
    foreach ($rule in $giving) {
        if (@($facts | Where-Object { Test-LambekHold -Fact $_ -Condition (& $flip $rule.Condition) }).Count -gt 0) { $ruledOut.Add($rule); continue }
        # (what else told it would explain: the things told that a rule from the same condition gives)
        $same = @($rules | Where-Object { [LambekBoard]::Canonical((Get-LambekCoreTermOf -Core "$($_.Condition.Core)")) -ceq [LambekBoard]::Canonical((Get-LambekCoreTermOf -Core "$($rule.Condition.Core)")) })
        $explains = @($facts | Where-Object { $fact = $_; -not (Test-LambekHold -Fact $fact -Condition $observed) -and @($same | Where-Object { Test-LambekHold -Fact $fact -Condition (& $then $_) }).Count -gt 0 })
        $candidates.Add([pscustomobject]@{ Rule = $rule; Explains = $explains; Order = $candidates.Count })
    }
    if ($candidates.Count -eq 0 -and $ruledOut.Count -eq 0) { return $null }
    $ranked = @($candidates | Sort-Object -Stable { - $_.Explains.Count }, { $_.Order })
    $sentence = {
        param($fact)
        $said = Get-LambekFactSentence -Fact $fact -Register 'vous'
        if ($said) { return (Format-LambekInline -Text $said -Language $Language) }
        return ((Get-LambekLexicon -Language $Language).Dialogue.Say['Quote'] -f "$($fact.Text)".Trim())
    }
    if ($ranked.Count -gt 0) { $lines.Add(($abduction[$(if ($ranked.Count -eq 1) { 'PossibleOne' } else { 'PossibleMany' })] -f $ranked.Count)) }
    foreach ($candidate in $ranked) {
        $lines.Add((Get-LambekWhyElided -Text ($abduction['Maybe'] -f (& $sentence $candidate.Rule.Condition), (Format-LambekFact -Fact $candidate.Rule -Language $Language -Register 'vous' -Bare).TrimEnd('.')) -Language $Language))
        foreach ($other in $candidate.Explains) { $lines.Add(($abduction['AlsoExplains'] -f (& $sentence $other))) }
    }
    foreach ($rule in $ruledOut) { $lines.Add((Get-LambekWhyElided -Text ($abduction['Not'] -f (& $sentence $rule.Condition)) -Language $Language)) }

    # The question that would tell them apart: something a rule gives from one of them, that was not told either way
    if ($ranked.Count -gt 0) {
        $best = $null
        foreach ($candidate in $ranked) {
            $from = Get-LambekCoreTermOf -Core "$($candidate.Rule.Condition.Core)"
            foreach ($rule in $rules) {
                if ([LambekBoard]::Canonical((Get-LambekCoreTermOf -Core "$($rule.Condition.Core)")) -cne [LambekBoard]::Canonical($from)) { continue }
                $consequence = & $then $rule
                if (Test-LambekHold -Fact $observed -Condition $consequence) { continue }
                if (@($facts | Where-Object { (Test-LambekHold -Fact $_ -Condition $consequence) -or (Test-LambekHold -Fact $_ -Condition (& $flip $consequence)) }).Count -gt 0) { continue }
                # (one the others do not give tells them apart; with one explanation, it checks it)
                $shared = @($ranked | Where-Object { $_ -ne $candidate } | Where-Object {
                        $other = Get-LambekCoreTermOf -Core "$($_.Rule.Condition.Core)"
                        @($rules | Where-Object { [LambekBoard]::Canonical((Get-LambekCoreTermOf -Core "$($_.Condition.Core)")) -ceq [LambekBoard]::Canonical($other) -and "$($_.Then)" -ceq "$($rule.Then)" }).Count -gt 0
                    }).Count
                if ($shared -eq 0) { $best = [pscustomobject]@{ Rule = $rule; Candidate = $candidate }; break }
            }
            if ($best) { break }
        }
        if ($best) {
            $asked = Get-LambekWhyElided -Text ($abduction['Ask'] -f (& $sentence $best.Rule)) -Language $Language
            $lines.Add(($abduction[$(if ($ranked.Count -gt 1) { 'Decide' } else { 'Check' })] -f $asked))
            $lines.Add((Get-LambekWhyElided -Text ($abduction['IfNo'] -f (& $sentence $best.Candidate.Rule.Condition)) -Language $Language))
        }
    }
    Set-LambekLastProof -Facts @($giving)
    return ($lines -join "`n")
}
