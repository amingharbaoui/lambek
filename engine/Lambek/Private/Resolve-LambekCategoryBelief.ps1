function Resolve-LambekCategoryBelief {
    param(
        [object[]] $Items,
        [object[]] $Known,
        [string] $Language,
        # Only what the answer is, in the four values, and nothing said or kept: for a conclusion worked out again
        [switch] $Check
    )

    # "Alice croit-elle que Tom est noir ?": answered from what Alice was told to believe, and to know, alone; never
    # from what is so, nor from what anyone else believes ("Alice croit que tous les chats sont noirs", "Alice croit que
    # Tom est un chat": yes; "Tom est un chat" told as so: Alice may not know it). Yes when what she believes cannot be
    # true without it, no when it cannot be true with it, else it cannot be concluded; what she believes cannot all be
    # true together, nothing is concluded from it either. Told that she does not believe it ("Alice ne croit pas que Tom
    # est noir"): no; told both that she believes it and that she does not, the four values: both, said as what was told
    # that cannot be true together
    $asked = @($Items | Where-Object { $_.Item.Kind -eq 'askbelieve' })
    if ($asked.Count -ne 1) { return $null }
    $ask = $asked[0].Item
    $holder = $ask.Holder.Individual.Key
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say

    # What is told with the question is kept as told
    $facts = @(foreach ($entry in $Items) { if (-not "$($entry.Item.Kind)".StartsWith('ask')) { ConvertTo-LambekCategoryFact -Sentence $entry.Sentence -Item $entry.Item -Language $Language } })
    $told = [System.Collections.Generic.List[object]]::new()
    foreach ($entry in $Known) { $told.Add($entry) }
    $k = 0
    foreach ($entry in $Items) { if (-not "$($entry.Item.Kind)".StartsWith('ask')) { $told.Add([pscustomobject]@{ Fact = $facts[$k]; Item = $entry.Item }); $k++ } }
    $held = { param($item) $item.PSObject.Properties['Holder'] -and $item.Holder -and $item.Holder.Individual -and $item.Holder.Individual.Key -eq $holder }
    $beliefs = @($told | Where-Object { $_.Fact -and (& $held $_.Item) -and ($_.Item.Kind -eq 'believe' -or ($_.Item.PSObject.Properties['Attitude'] -and $_.Item.Attitude -eq 'know')) })
    $content = { param($item) if ($item.Kind -eq 'believe') { $item.Content } else { $item } }
    $inner = { param($item) "$((Get-LambekCategorySignature -Item $item) -replace '\|', '~')" }
    $believed = { param($item) "category(believe|$holder|$(& $inner $item))" }

    $atoms = @{}
    $statements = [LambekCategoryStatement[]] @($beliefs | ForEach-Object { ConvertTo-LambekCategoryStatement -Item (& $content $_.Item) -Atoms $atoms })
    $keys = [string[]] @($beliefs | ForEach-Object { Get-LambekCategorySignature -Item (& $content $_.Item) })
    $said = $ask.Content
    $asking = @{ is = 'askis'; does = 'askdoes'; all = 'askall'; no = 'askno'; some = 'asksome'; somenot = 'asksomenot'; isnot = 'askis'; doesnot = 'askdoes' }
    $flip = $said.Kind -in 'isnot', 'doesnot'
    $question = $said.PSObject.Copy()
    $question.Kind = $asking[$said.Kind]
    $who = $(if ($said.Individual) { $said.Individual.Key } else { '' })
    $answer = 'unknown'
    $found = $null
    # What she believes cannot all be true together: of it, what the question reaches through the words and the ones
    # they share is taken alone, when it can be true ("Alice croit que Rex est petit", "Alice croit que Rex est grand",
    # then "Alice croit-elle que Tom est noir ?"), as for what is so
    $clashing = $null
    if ($statements.Count -gt 0 -and -not [LambekCategories]::Satisfiable($statements)) {
        $reached = @(Select-LambekCategoryReached -Premises @($beliefs | ForEach-Object { [pscustomobject]@{ Fact = $_.Fact; Item = (& $content $_.Item) } }) -Ask $question)
        $nearAtoms = @{}
        $nearStatements = [LambekCategoryStatement[]] @($reached | ForEach-Object { ConvertTo-LambekCategoryStatement -Item (& $content $beliefs[$_].Item) -Atoms $nearAtoms })
        if ($reached.Count -lt $beliefs.Count -and $reached.Count -gt 0 -and [LambekCategories]::Satisfiable($nearStatements)) {
            $beliefs = @($reached | ForEach-Object { $beliefs[$_] })
            $atoms = $nearAtoms
            $statements = $nearStatements
            $keys = [string[]] @($beliefs | ForEach-Object { Get-LambekCategorySignature -Item (& $content $_.Item) })
        }
        else { $clashing = @([LambekCategories]::Smallest($statements, $null) | ForEach-Object { $beliefs[$_] }) }
    }
    # (and what she was told to believe, the very sentence asked, is believed whatever else she believes: nothing else
    # is concluded from what cannot all be true)
    if ($clashing) {
        $exact = @(for ($i = 0; $i -lt $beliefs.Count; $i++) { if ((& $inner (& $content $beliefs[$i].Item)) -eq "$(& $inner $said)") { $i } })
        if ($exact.Count -gt 0) {
            $answer = 'yes'
            $found = [pscustomobject]@{ Indices = [int[]] @($exact[0]); Least = $true; Checked = 1 }
        }
    }
    elseif ($statements.Count -gt 0 -and [LambekCategories]::Satisfiable($statements)) {
        $yes = Get-LambekCategoryOpposite -Item $question -Atoms $atoms -Individual $who -No:$flip
        $found = [LambekCategories]::Shortest($statements, $yes, $keys, [LambekCategories]::DefaultBudget)
        if ($found) { $answer = 'yes' }
        else {
            $no = Get-LambekCategoryOpposite -Item $question -Atoms $atoms -Individual $who -No:(-not $flip)
            $found = [LambekCategories]::Shortest($statements, $no, $keys, [LambekCategories]::DefaultBudget)
            if ($found) { $answer = 'no' }
        }
    }

    # (what she was told not to believe, the very sentence asked)
    $askedSign = "$(& $inner $said)"
    $denied = @($told | Where-Object { $_.Fact -and $_.Item.Kind -eq 'notbelieve' -and (& $held $_.Item) -and (& $inner $_.Item.Content) -eq $askedSign })
    $verdict = Get-LambekVerdict -For ($answer -eq 'yes') -Against ($answer -eq 'no' -or $denied.Count -gt 0)
    if ($Check) { return $verdict }

    $lines = [System.Collections.Generic.List[string]]::new()
    # (what she believes that cannot all be true together, said after the answer in the words learned for it; a
    # language that has learned none says the answer alone)
    $clashed = {
        if (-not $clashing -or -not $data['BeliefClashToo']) { return }
        $lines.Add($data['BeliefClashToo'])
        foreach ($entry in $clashing) { $lines.Add("- $(Format-LambekFact -Fact $entry.Fact -Language $Language -Register 'vous' -Bare)") }
    }
    if ($verdict -eq 'both' -and $denied.Count -gt 0) {
        $lines.Add($data['Contradiction'])
        $used = @(@($found.Indices | ForEach-Object { $beliefs[$_] }) + @($denied[0]))
        foreach ($entry in $used) { $lines.Add("- $(Format-LambekFact -Fact $entry.Fact -Language $Language -Register 'vous' -Bare)") }
        Set-LambekLastProof -Facts @($used | ForEach-Object { $_.Fact }) -Verdict 'both'
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    if ($answer -eq 'unknown' -and $denied.Count -gt 0) {
        $lines.Add($data['NoShort'])
        if ($data['Because']) { $lines.Add($data['Because']) }
        $lines.Add("- $(Format-LambekFact -Fact $denied[0].Fact -Language $Language -Register 'vous' -Bare)")
        Set-LambekLastProof -Facts @($denied[0].Fact) -Verdict 'false'
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    # The answer said as it was told of the one who believes, with the words asked: "Alice croit que Tom est noir"
    $lead = $null
    foreach ($belief in @($told | Where-Object { $_.Fact -and (& $held $_.Item) -and $_.Item.Kind -eq 'believe' -and $_.Item.Holder.Verb -eq $ask.Holder.Verb })) {
        $at = [regex]::Match("$($belief.Fact.Text)", "(?i)^(?<lead>.*?[\s,]+$([regex]::Escape("$($belief.Item.Holder.Said)")))\s")
        if ($at.Success) { $lead = $at.Groups['lead'].Value; break }
    }
    $sentence = $(if ($lead) { "$lead $($ask.Inner)" } else { $null })
    if ($answer -eq 'unknown') {
        Set-LambekLastProof
        # (else as it was asked)
        if (-not $sentence) { $sentence = "$($asked[0].Sentence.Text)".Trim().TrimEnd('?').Trim() }
        $lines.Add(($data['Unknown'] -f ($say['Quote'] -f $sentence)))
        & $clashed
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    $used = @($found.Indices | ForEach-Object { $beliefs[$_] })
    $lines.Add($(if ($answer -eq 'yes' -and $sentence -and $data['Yes']) { $data['Yes'] -f $sentence } elseif ($answer -eq 'yes') { $data['YesShort'] } else { $data['NoShort'] }))
    if ($data['Because']) { $lines.Add($data['Because']) }
    foreach ($entry in $used) { $lines.Add("- $(Format-LambekFact -Fact $entry.Fact -Language $Language -Register 'vous' -Bare)") }
    & $clashed
    # What the answer rests on, for a "pourquoi ?" and the checker: each belief as what Alice believes, and what she
    # believes or not as the conclusion
    $opposite = @{ is = 'isnot'; isnot = 'is'; does = 'doesnot'; doesnot = 'does'; all = 'somenot'; somenot = 'all'; no = 'some'; some = 'no' }
    $concluded = $said.PSObject.Copy()
    if ($answer -eq 'no') { $concluded.Kind = $opposite[$said.Kind] }
    Set-LambekLastProof -Facts @($used | ForEach-Object { $_.Fact }) -Conclusion @(& $believed $concluded) `
        -Forms @($used | ForEach-Object { & $believed (& $content $_.Item) }) -Least $found -Verdict $verdict
    # (what is concluded, and the beliefs it rests on, kept so that what falls with a thing taken back can be said; only
    # yes, said as a sentence of the one who believes it)
    if ($answer -eq 'yes' -and $sentence) {
        Add-LambekDerivation -Item $ask -Key "belief:$holder|$askedSign" -Verdict 'true' -Sentence $sentence -Facts @($used | ForEach-Object { $_.Fact }) `
            -Check @{ Kind = 'belief'; Entry = $asked[0]; Language = $Language }
    }
    # (no too: what she believes, said with the sentence turned the other way, "Alice croit que Tom n'est pas noir"; a
    # language that learned no words to say what no longer holds says it does not know it now, with the sentence asked,
    # which is not known either way then)
    if ($answer -eq 'no' -and $lead) {
        $turned = $null
        if ($data['Fallen']) {
            $shape = @{ is = 'isnot'; does = 'isnot'; isnot = 'is'; doesnot = 'is' }[$said.Kind]
            $inside = $(if ($shape) { Get-LambekCategorySentence -Item $said -Shape $shape -Language $Language -Plain })
            if ($inside) { $turned = "$lead $inside" }
        }
        elseif ($sentence) { $turned = $sentence }
        if ($turned) {
            Add-LambekDerivation -Item $ask -Key "belief:$holder|$askedSign" -Verdict 'false' -Sentence $turned -Facts @($used | ForEach-Object { $_.Fact }) `
                -Check @{ Kind = 'belief'; Entry = $asked[0]; Language = $Language }
        }
    }
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
}

function Get-LambekCategoryBeliefClash {
    param(
        # What was told before, read (Get-LambekCategoryKnown), and the sentences of this message with the things told
        # they are kept as (in the order of the sentences that are no question)
        [object[]] $Known,
        [object[]] $Items,
        [object[]] $Facts,
        [string] $Language
    )

    # Said at once when what is told now about what someone believes cannot be true with what was told: "Alice croit que
    # Rex est noir" and "Alice ne croit pas que Rex est noir", told together or one after the other, here or in another
    # conversation (the lines of the sentences, as they were told, under the words for a clash). And what one believes
    # cannot all be true together ("Alice croit que Rex est petit", "Alice croit que Rex est grand"): what was told can be
    # true, so it is said apart, in the words learned for it; a language that has learned none says nothing of it.
    # Returned: the lines, and the things told and what the dictionaries said, for a "pourquoi ?"
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $lines = [System.Collections.Generic.List[string]]::new()
    $used = [System.Collections.Generic.List[object]]::new()
    $read = [System.Collections.Generic.List[string]]::new()
    $result = [pscustomobject]@{ Lines = $lines; Facts = $used; Read = $read }
    $held = { param($item) $item.PSObject.Properties['Holder'] -and $item.Holder -and $item.Holder.Individual }
    $inner = { param($item) "$((Get-LambekCategorySignature -Item $item) -replace '\|', '~')" }
    $now = [System.Collections.Generic.List[object]]::new()
    $k = 0
    foreach ($entry in $Items) {
        if ("$($entry.Item.Kind)".StartsWith('ask')) { continue }
        $item = $entry.Item
        if (($item.Kind -in 'believe', 'notbelieve' -or ($item.PSObject.Properties['Attitude'] -and $item.Attitude -eq 'know')) -and (& $held $item)) { $now.Add([pscustomobject]@{ Fact = $Facts[$k]; Item = $item }) }
        $k++
    }
    if ($now.Count -eq 0) { return $result }
    # (what one knows, one believes: "Alice sait que Rex est noir" is with what Alice believes, the sentence itself)
    $knows = { param($item) $item.PSObject.Properties['Attitude'] -and $item.Attitude -eq 'know' -and (& $held $item) }
    $known = @($Known | Where-Object { $_.Fact -and (($_.Item.Kind -in 'believe', 'notbelieve' -and (& $held $_.Item)) -or (& $knows $_.Item)) })
    $all = @(@($known) + @($now))
    $believes = { param($entry) $entry.Item.Kind -eq 'believe' -or (& $knows $entry.Item) }
    $what = { param($item) if ($item.Kind -in 'believe', 'notbelieve') { $item.Content } else { $item } }
    $bare = { param($entry) "- $(Format-LambekFact -Fact $entry.Fact -Language $Language -Register 'vous' -Bare)" }

    # Believed and not believed, the very same sentence, by the same one
    $paired = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($entry in $now) {
        $yes = & $believes $entry
        $sign = & $inner (& $what $entry.Item)
        $against = @($all | Where-Object { ((& $believes $_) -ne $yes) -and $_.Item.Holder.Individual.Key -eq $entry.Item.Holder.Individual.Key -and (& $inner (& $what $_.Item)) -eq $sign })
        if ($against.Count -eq 0 -or -not $data['Clash']) { continue }
        if (-not $paired.Add("$($entry.Item.Holder.Individual.Key)|$sign")) { continue }
        # (the one believed first, as it was told)
        $pair = @(@($against[0], $entry) | Sort-Object { if (& $believes $_) { 0 } else { 1 } })
        $lines.Add($data['Clash'])
        foreach ($one in $pair) { $lines.Add((& $bare $one)); $used.Add($one.Fact) }
    }

    # What one believes, told now, that cannot be true with the rest of what that one believes: worked out from what
    # that one believes alone, with what the words say by themselves and what the dictionaries say ("petit" is the
    # contrary of "grand"), as for what is so
    if (-not $data['BeliefClash']) { return $result }
    $holders = @($now | Where-Object { & $believes $_ } | ForEach-Object { $_.Item.Holder.Individual.Key } | Select-Object -Unique)
    foreach ($holder in $holders) {
        $premises = [System.Collections.Generic.List[object]]::new()
        foreach ($entry in @($all | Where-Object { (& $believes $_) -and $_.Item.Holder.Individual.Key -eq $holder })) {
            $premises.Add([pscustomobject]@{ Fact = $entry.Fact; Item = (& $what $entry.Item) })
        }
        Add-LambekCategoryAssumed -Premises $premises -Items @() -Language $Language
        # (what the dictionary says a word is a kind of, when it makes what is believed contradict itself, is left out)
        [void] (Get-LambekCategoryStatementSet -Premises $premises)
        $smallest = @(Find-LambekCategoryNewClash -Premises $premises -Now @($now | ForEach-Object { $_.Fact }))
        if ($smallest.Count -eq 0) { continue }
        $lines.Add($data['BeliefClash'])
        foreach ($i in $smallest) { if ($premises[$i].Fact) { $lines.Add((& $bare $premises[$i])); $used.Add($premises[$i].Fact) } }
        foreach ($i in $smallest) {
            if ($premises[$i].Fact) { continue }
            $item = $premises[$i].Item
            $line = $null
            if ($item.PSObject.Properties['Circle'] -and $item.Circle) { $line = Format-LambekCategoryCircle -Circle $item.Circle -Language $Language }
            elseif ($item.PSObject.Properties['Contrary'] -and $item.Contrary) { $line = Format-LambekComparisonContrary -Contrary $item.Contrary -Language $Language }
            if ($line) { $lines.Add($line); $read.Add($line) }
        }
    }
    return $result
}
