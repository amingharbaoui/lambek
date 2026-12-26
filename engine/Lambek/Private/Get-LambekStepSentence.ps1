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
    # A value no part says, because the part that would say it also says values not set ("create a folder": the part
    # is "a {Kind} named {Name} in {Parent}"): that part, one at a time, said without the values not set, each with the
    # word before it ("named", "in"), and kept only when the sentence reads back to the plan
    if (-not $Unchecked -and $Step.Output -ne 'mcp' -and -not ($best -and @($best.Differ).Count -eq 0)) {
        for ($f = 0; $f -lt $template.Count; $f++) {
            $text = $template[$f]
            $conditions = [System.Collections.Generic.List[string]]::new()
            while ($text -match '^(?<cond>[?!][A-Za-z]+(?:=[\w.-]+)?)(?: (?<rest>.*))?$') { $conditions.Add($Matches['cond']); $text = [string] $Matches['rest'] }
            $kept = [System.Collections.Generic.List[string]]::new()
            $short = $false
            $holds = $true
            foreach ($condition in $conditions) {
                $null = $condition -match '^(?<sign>[?!])(?<name>[A-Za-z]+)(?:=(?<value>[\w.-]+))?$'
                $isSet = $values.Contains($Matches['name'])
                if ($isSet -and $Matches['value']) {
                    $wanted = $Matches['value']
                    $raw = $values[$Matches['name']]
                    $isSet = [string] $raw -eq $wanted -or [string] (Format-LambekHumanValue -Name $Matches['name'] -Value $raw -Units $Units) -eq $wanted
                }
                if ($Matches['sign'] -eq '?' -and -not $isSet -and -not $Matches['value']) { $short = $true; continue }
                if (($Matches['sign'] -eq '?' -and -not $isSet) -or ($Matches['sign'] -eq '!' -and $isSet)) { $holds = $false }
                $kept.Add($condition)
            }
            if (-not $short -or -not $holds) { continue }
            foreach ($placeholder in @([regex]::Matches($text, '\{(?<name>[A-Za-z]+)(?:\|lower)?\}') | ForEach-Object { $_.Groups['name'].Value })) {
                if (-not $values.Contains($placeholder)) { $text = [regex]::Replace($text, "(?:\S+\s+)?\{$placeholder(?:\|lower)?\}", '') }
            }
            $text = ($text -replace '\s+', ' ').Trim()
            # (the part must still say a value: by a placeholder, or by the value its condition names, "?Kind=carpeta
            # una carpeta")
            $named = @($kept | Where-Object { $_ -match '^[?!][A-Za-z]+=' }).Count -gt 0
            if (-not $text -or ($text -notmatch '\{' -and -not $named)) { continue }
            $shorter = @($template)
            $shorter[$f] = (@($kept) + $text) -join ' '
            $sentence = ConvertTo-LambekSentence -Template $shorter -Parameters $values -Units $Units -Plain $plain
            $sentence = ConvertTo-LambekSpoken -Text $sentence -Language $Language
            $differ = Test-LambekRoundTrip -Step $Step -Sentence $sentence -Language $Language
            if ($null -ne $differ -and @($differ).Count -eq 0) { return $sentence }
        }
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
