function Get-LambekStepSentence {
    param(
        [pscustomobject] $Step,
        [string] $Language,
        [hashtable] $Units,

        # Say it without reading it back (the reading back itself uses this)
        [switch] $Unchecked
    )

    $action = (Get-LambekAction -Id $Step.Action).Action
    $template = @()
    if ($action.ContainsKey('Say')) {
        if ($action.Say.ContainsKey($Language)) { $template = $action.Say[$Language] }
        else { $template = $action.Say['en'] }
    }

    # The values that are words of the pack are said in the language of the answer ("Class": "classe")
    $values = [ordered]@{}
    foreach ($name in $Step.Parameters.Keys) {
        $value = $Step.Parameters[$name]
        # A kind the language has its own words for ("temporary": "fichiers temporaires") is said with them
        if ($value -is [string] -and $Units.ContainsKey($value)) { $values[$name] = $value; continue }
        $values[$name] = ConvertTo-LambekLocalValue -Action $action -Name $name -Value $value -Language $Language
    }
    $plain = @($action.Parameters | Where-Object { $_.ContainsKey('Words') } | ForEach-Object { $_.Name })

    # The sentence must say the plan: it is read back with the same grammar, and kept when it gives the same action
    # and the same values. Names and places go between quotes when needed. A value the sentence does not give back
    # is said as it is, after the sentence; when even the action differs, the whole plan is said as it is
    $best = $null
    foreach ($quote in 'None', 'Needed', 'All') {
        $sentence = ConvertTo-LambekSentence -Template $template -Parameters $values -Units $Units -Quote $quote -Plain $plain
        $sentence = ConvertTo-LambekSpoken -Text $sentence -Language $Language
        if ($Unchecked -or $Step.Output -eq 'mcp') { return $sentence }
        $differ = Test-LambekRoundTrip -Step $Step -Sentence $sentence -Language $Language
        if ($null -eq $differ) { continue }
        if (@($differ).Count -eq 0) { return $sentence }
        if (-not $best -or @($differ).Count -lt @($best.Differ).Count) { $best = [pscustomobject]@{ Sentence = $sentence; Differ = @($differ) } }
    }
    if (-not $best) {
        Write-Verbose "Read back, the sentence does not give the action: the plan is said as it is."
        return Format-LambekLiteralStep -Step $Step -Action $action -Language $Language -Units $Units
    }
    $exact = foreach ($name in $best.Differ) {
        if ($Step.Parameters.Contains($name)) { "$name = $(Format-LambekHumanValue -Name $name -Value $Step.Parameters[$name] -Units $Units)" }
        else { "$name = -" }
    }
    return "$($best.Sentence) ($($exact -join ', '))"
}
