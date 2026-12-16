function Resolve-LambekCountQuestion {
    param(
        [pscustomobject] $Ask,
        [string] $Language,
        # Only what the answer is, in the four values, and nothing said or kept: for a conclusion worked out again
        [switch] $Check
    )

    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $ask = $Ask.Item
    $counted = @(Get-LambekCountKnown -Language $Language)
    $rules = @(Get-LambekCategoryKnown -Language $Language | Where-Object { $_.Item.Kind -in 'all', 'no' -and -not ($_.Item.PSObject.Properties['Default'] -and $_.Item.Default) })
    $subject = [string[]] @($ask.Subject.Atoms)
    $predicate = [string[]] @($ask.Predicate.Atoms)
    # (one told: at least so many of a kind narrower than the one asked of, being something narrower, say at least as
    # many of it; at most so many of a kind wider, being something wider, say at most as many)
    $upward = {
        param($told)
        $s = Test-LambekCountWithin -Narrow ([string[]] @($told.Item.Subject.Atoms)) -Wide $subject -Known $rules
        if ($null -eq $s) { return $null }
        $p = Test-LambekCountWithin -Narrow ([string[]] @($told.Item.Predicate.Atoms)) -Wide $predicate -Known $rules
        if ($null -eq $p) { return $null }
        , @(@($s) + @($p))
    }
    $downward = {
        param($told)
        $s = Test-LambekCountWithin -Narrow $subject -Wide ([string[]] @($told.Item.Subject.Atoms)) -Known $rules
        if ($null -eq $s) { return $null }
        $p = Test-LambekCountWithin -Narrow $predicate -Wide ([string[]] @($told.Item.Predicate.Atoms)) -Known $rules
        if ($null -eq $p) { return $null }
        , @(@($s) + @($p))
    }
    # (the first that does, the fewest things it rests on first)
    $first = {
        param([scriptblock] $fits, [scriptblock] $way)
        $best = $null
        foreach ($told in $counted) {
            if (-not (& $fits $told.Item.Count)) { continue }
            $rests = & $way $told
            if ($null -eq $rests) { continue }
            if ($null -eq $best -or @($rests).Count -lt @($best.Rests).Count) { $best = [pscustomobject]@{ Told = $told; Rests = @($rests) } }
        }
        $best
    }
    $least = $ask.Count.Least
    $most = $ask.Count.Most
    $yes = @()
    $no = @()
    if ($null -ne $least) {
        $over = & $first { param($c) $null -ne $c.Least -and $c.Least -ge $least } $upward
        $under = & $first { param($c) $null -ne $c.Most -and $c.Most -lt $least } $downward
        if ($over) { $yes += $over }
        if ($under) { $no += $under }
    }
    if ($null -ne $most) {
        $within = & $first { param($c) $null -ne $c.Most -and $c.Most -le $most } $downward
        $beyond = & $first { param($c) $null -ne $c.Least -and $c.Least -gt $most } $upward
        if ($within) { $yes += $within }
        if ($beyond) { $no += $beyond }
    }
    $asked = @(@($least, $most) | Where-Object { $null -ne $_ }).Count
    if ($Check) { return Get-LambekVerdict -For ($no.Count -eq 0 -and $yes.Count -eq $asked) -Against ($no.Count -gt 0) }
    $lines = [System.Collections.Generic.List[string]]::new()
    $list = {
        param($found)
        $shown = @{}
        $steps = @(foreach ($one in $found) { $one.Told.Fact; foreach ($rule in $one.Rests) { $rule.Fact } })
        foreach ($fact in $steps) {
            if (-not $fact) { continue }
            $line = "- $(Format-LambekFact -Fact $fact -Language $Language -Register 'vous' -Bare)"
            if (-not $shown.ContainsKey($line)) { $shown[$line] = $true; $lines.Add($line) }
        }
        , $steps
    }
    $forms = {
        param($found)
        @(foreach ($one in $found) {
                ConvertTo-LambekCountForm -Item $one.Told.Item
                foreach ($rule in $one.Rests) { "category($(Get-LambekCategorySignature -Item $rule.Item))" }
            }) | Select-Object -Unique
    }
    if ($no.Count -gt 0) {
        $lines.Add($data['NoShort'])
        if ($data['Because']) { $lines.Add($data['Because']) }
        $steps = & $list @($no[0])
        $way = $(if ($null -ne $least -and $null -ne $no[0].Told.Item.Count.Most -and $no[0].Told.Item.Count.Most -lt $least) { 'notleast' } else { 'notmost' })
        Set-LambekLastProof -Facts @($steps | Where-Object { $_ } | Select-Object -Unique) -Conclusion @(ConvertTo-LambekCountForm -Item $ask -Way $way) -Forms @(& $forms @($no[0]))
        # (kept too, said as what is not true, in the words learned for it: "il n'est pas vrai qu'au moins trois chats
        # sont noirs"; a language that learned no words to say what no longer holds says it does not know it now, with
        # the sentence asked, which is not known either way then)
        $statement = ConvertTo-LambekOtherSide -Text $ask.Statement -Language $Language -Register 'vous'
        if (-not $statement) { $statement = $ask.Statement }
        $statement = "$statement".Trim().TrimEnd('.')
        $turned = $null
        if ($data['Fallen']) {
            if ($data['NotThat'] -and $statement) {
                # (with a small letter when it starts with the words that say how many, "au moins", as the question did)
                $counting = (Get-LambekLexicon -Language $Language).Dialogue['General']['Counting']
                $opening = @(foreach ($way in 'AtLeast', 'AtMost', 'Exactly') { @($counting[$way]) | Where-Object { $_ } })
                $plainStart = ConvertTo-LambekNormalizedText -Text $statement
                if (@($opening | Where-Object { $plainStart.StartsWith((ConvertTo-LambekNormalizedText -Text "$_") + ' ') }).Count -gt 0) { $statement = $statement.Substring(0, 1).ToLowerInvariant() + $statement.Substring(1) }
                $turned = $data['NotThat'] -f $statement
                foreach ($rule in @($data['NotThatElide'])) { if ($rule) { $turned = [regex]::Replace($turned, "$($rule[0])", "$($rule[1])") } }
            }
        }
        elseif ($statement) { $turned = $statement }
        if ($turned) {
            Add-LambekDerivation -Item $ask -Key (@(if ($null -ne $least) { ConvertTo-LambekCountForm -Item $ask -Way 'least' }; if ($null -ne $most) { ConvertTo-LambekCountForm -Item $ask -Way 'most' }) -join ' ') -Verdict 'false' -Sentence $turned `
                -Facts @($steps | Where-Object { $_ } | Select-Object -Unique) -Check @{ Kind = 'count'; Ask = [pscustomobject]@{ Item = $ask }; Language = $Language }
        }
    }
    elseif ($yes.Count -eq $asked) {
        $lines.Add($data['YesShort'])
        if ($data['Because']) { $lines.Add($data['Because']) }
        $steps = & $list $yes
        $concluded = @(if ($null -ne $least) { ConvertTo-LambekCountForm -Item $ask -Way 'least' }; if ($null -ne $most) { ConvertTo-LambekCountForm -Item $ask -Way 'most' })
        Set-LambekLastProof -Facts @($steps | Where-Object { $_ } | Select-Object -Unique) -Conclusion $concluded -Forms @(& $forms $yes)
        # (what is concluded, and what it rests on, kept so that what falls with a thing taken back can be said: the
        # sentence asked, said as told, "au moins deux chats sont noirs")
        $statement = ConvertTo-LambekOtherSide -Text $ask.Statement -Language $Language -Register 'vous'
        if (-not $statement) { $statement = $ask.Statement }
        Add-LambekDerivation -Item $ask -Key ($concluded -join ' ') -Verdict 'true' -Sentence "$statement".Trim().TrimEnd('.') `
            -Facts @($steps | Where-Object { $_ } | Select-Object -Unique) -Check @{ Kind = 'count'; Ask = [pscustomobject]@{ Item = $ask }; Language = $Language }
    }
    else {
        Set-LambekLastProof
        $said = ConvertTo-LambekOtherSide -Text $ask.Statement -Language $Language -Register 'vous'
        if (-not $said) { $said = $ask.Statement }
        $said = $said.Trim().TrimEnd('.')
        # (with a small letter where the question had one: "au moins quatre chats sont noirs")
        if ("$($ask.Statement)" -cmatch '^\p{Ll}' -and $said) { $said = $said.Substring(0, 1).ToLowerInvariant() + $said.Substring(1) }
        $lines.Add(($data['Unknown'] -f ($say['Quote'] -f $said)))
    }
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = @() }
}
