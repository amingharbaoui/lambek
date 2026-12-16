function Get-LambekProblemTrigger {
    # The words without which no message is a problem, in every language, read once: a quick look before any reading
    if ($null -ne $script:ProblemTrigger) { return $script:ProblemTrigger }
    $problem = [System.Collections.Generic.List[string]]::new()
    $question = [System.Collections.Generic.List[string]]::new()
    foreach ($language in Get-LambekAvailableLanguage) {
        $dialogue = (Get-LambekLexicon -Language $language).Dialogue
        if (-not $dialogue -or -not $dialogue['Problems']) { continue }
        $p = $dialogue['Problems']
        foreach ($key in 'More', 'Fewer', 'Times', 'TimesFewer', 'Together') { foreach ($phrase in @($p[$key])) { $problem.Add((ConvertTo-LambekPhrasePattern -Phrase $phrase)) } }
        foreach ($rule in @($p['Rewrite'])) { $problem.Add(($rule[0] -replace '^\(\?i\)', '')) }
        foreach ($key in 'Left', 'Right', 'Next', 'Between', 'Middle', 'End', 'Row') { foreach ($phrase in @($p['Places'][$key])) { $problem.Add((ConvertTo-LambekPhrasePattern -Phrase $phrase)) } }
        foreach ($key in 'Who', 'Order', 'WhereIs') { foreach ($phrase in @($p['Places'][$key])) { $question.Add((ConvertTo-LambekPhrasePattern -Phrase $phrase)) } }
        foreach ($phrase in @($dialogue['General']['HowMany'])) { $question.Add((ConvertTo-LambekPhrasePattern -Phrase $phrase)) }
    }
    $options = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    $script:ProblemTrigger = [pscustomobject]@{
        Problem  = [regex]::new("(?:$($problem -join '|'))", $options)
        Question = [regex]::new("(?:$($question -join '|'))", $options)
    }
    return $script:ProblemTrigger
}
