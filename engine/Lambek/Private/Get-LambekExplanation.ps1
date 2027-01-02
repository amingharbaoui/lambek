function Get-LambekExplanation {
    param(
        [pscustomobject] $Plan,
        [object] $Step,
        [string] $Language
    )

    $answer = (Get-LambekLexicon -Language $Language).Answer
    $lines = [System.Collections.Generic.List[string]]::new()
    $steps = @($Plan.Steps)
    if ($Step) { $steps = @($steps | Where-Object Step -EQ $Step) }

    foreach ($item in $steps) {
        if (-not $item.Action) {
            $lines.Add(($answer.ExplainStep -f $item.Step, $item.Clause))
            continue
        }
        # A step still missing something is said as the user wrote it
        $sentence = $item.Clause
        if ($item.Status -eq 'Ready') { $sentence = Get-LambekStepSentence -Step $item -Language $Language -Units $answer.Units }
        $lines.Add(($answer.ExplainStep -f $item.Step, $sentence))
        foreach ($line in Get-LambekDerivation -Step $item -Language $Language) { $lines.Add($line) }
        $lines.Add(($answer.ExplainAction -f $item.Action, $answer.RiskWords["$($item.Risk)"]))

        $parameters = @($item.Parameters.Keys | ForEach-Object {
                "$_ $(Format-LambekHumanValue -Name $_ -Value $item.Parameters[$_] -Units $answer.Units)"
            })
        if ($parameters.Count -gt 0) { $lines.Add(($answer.ExplainParams -f ($parameters -join ', '))) }

        if ($item.Types) {
            if ($item.Status -eq 'Ready') { $lines.Add(($answer.ExplainGrammar -f $item.Types)) }
            else { $lines.Add(($answer.ExplainGrammarOpen -f $item.Types)) }
        }
        if ($item.Check -and $item.Output -eq 'mcp') {
            if ($item.Check.IsValid) { $lines.Add($answer.ExplainMcp) }
            else { $lines.Add(($answer.ExplainMcpBlocked -f (($item.Check.Violations | ForEach-Object Text) -join ' '))) }
        }
        elseif ($item.Check) {
            if ($item.Check.IsValid) { $lines.Add($answer.ExplainSafe) }
            else { $lines.Add(($answer.ExplainBlocked -f (($item.Check.Violations | ForEach-Object Rule | Select-Object -Unique) -join ', '))) }
        }
    }

    if (-not $Step -and $Plan.Steps.Count -gt 1) {
        $lines.Add(($answer.ExplainOrder -f ($Plan.Order -join ', ')))
    }
    return $lines -join "`n"
}
