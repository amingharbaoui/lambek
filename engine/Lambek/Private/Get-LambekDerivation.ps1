function Get-LambekDerivation {
    param([pscustomobject] $Step, [string] $Language)

    # The reading said in words, from what the engine kept: the verb, the words read another way,
    # the choice between actions and its margin, the meaning on the reduction, the logical form, the reading back
    $explain = (Get-LambekLexicon -Language $Language).Answer.Explain
    $decimal = (Get-LambekLexicon -Language $Language).Answer.Units['Decimal']
    if (-not $Step.PSObject.Properties['Reading'] -or -not $Step.Reading) { return }
    $reading = $Step.Reading

    # A verb taken from another language is said in the language of the sentence, and the borrowing is told
    $borrowed = @{}
    if ($reading.PSObject.Properties['Borrowed'] -and $reading.Borrowed) { $borrowed = $reading.Borrowed }
    if ($reading.Head) {
        $verb = $reading.Head.Word
        if ($borrowed.Contains($verb)) { $verb = ConvertTo-LambekMatrixWord -Word $verb -From $borrowed[$verb] -To $Language }
        Format-LambekPlural -Template $explain.Verb -Language $Language -Values @($verb, [int] $reading.Readings)
    }
    $names = (Get-LambekLexicon -Language $Language).Answer.LanguageNames
    foreach ($word in @($borrowed.Keys)) {
        $explain.Borrowed -f $word, $names[$borrowed[$word]], (ConvertTo-LambekMatrixWord -Word $word -From $borrowed[$word] -To $Language)
    }
    foreach ($correction in @($reading.Corrections)) {
        if ($correction.PSObject.Properties['Sense'] -and $correction.Sense) { continue }
        $explain.Spelling -f $correction.From, $correction.To
    }

    # The choice: the best action, the next one, and the margin between them
    $candidates = @($reading.Candidates)
    if ($candidates.Count -gt 0) {
        $first = Get-LambekTitle -Action (Get-LambekAction -Id $candidates[0].Action).Action -Language $Language
        if ($candidates.Count -gt 1) {
            $second = Get-LambekTitle -Action (Get-LambekAction -Id $candidates[1].Action).Action -Language $Language
            $margin = [math]::Round($candidates[0].Score - $candidates[1].Score, 2)
            $explain.Choice -f $first, $second, $margin.ToString([cultureinfo]::InvariantCulture).Replace('.', $decimal)
        }
        else { $explain.Only -f $first }
    }
    if ($reading.Integrity) {
        # The constellation of the GPS fusion when there is one (six satellites, weighed by BLUE), else the scoring
        $seen = $reading.Integrity
        if ($seen.PSObject.Properties['Gps'] -and $seen.Gps) { $seen = $seen.Gps }
        $independent = ([double] $seen.Independent).ToString([cultureinfo]::InvariantCulture).Replace('.', $decimal)
        if (@($seen.Faults).Count -eq 0) { $explain.Signals -f $seen.Signals, $independent }
        else { $explain.Disagree -f $seen.Signals, $independent }
    }

    # The GPS verdict: the fused margin against its protection level, the residuals, the calibrated probability
    if ($reading.Integrity -and $reading.Integrity.PSObject.Properties['Gps'] -and $reading.Integrity.Gps) {
        $gps = $reading.Integrity.Gps
        $number = { param($value) ([double] $value).ToString('0.##', [cultureinfo]::InvariantCulture).Replace('.', $decimal) }
        $verdict = $explain.Available
        if (-not $gps.Available) { $verdict = $explain.Unavailable -f (@($gps.Reasons | ForEach-Object { $explain.Reasons[$_] }) -join ', ') }
        $explain.Gps -f (& $number $gps.Margin), (& $number $gps.Protection), (& $number $gps.ChiSquare), (& $number $gps.Limit), (& $number $gps.Probability), (& $number $gps.Needed), $verdict
    }

    # DisCoCat: the actions the reduction itself allows
    if (@($reading.Meaning).Count -gt 0) {
        $titles = @($reading.Meaning | ForEach-Object { Get-LambekTitle -Action (Get-LambekAction -Id $_).Action -Language $Language })
        $explain.Meaning -f ($titles -join ', ')
    }
    $form = Get-LambekLogicalForm -Step $Step
    if ($form) { $explain.Form -f $form }

    # The sentence said back was read again by the same grammar
    if ($Step.Output -ne 'mcp' -and $Step.Status -eq 'Ready') {
        $units = (Get-LambekLexicon -Language $Language).Answer.Units
        $said = Get-LambekStepSentence -Step $Step -Language $Language -Units $units
        if ($said -notmatch '\)$') { $explain.ReadBack }
    }
}
