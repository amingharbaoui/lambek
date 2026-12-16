function Resolve-LambekComparisonDegree {
    param([string] $Text)

    # What one is, from one it is more so than: "Max est grand", "Rex est plus grand que Max": "Rex est-il grand ?" ->
    # yes. One is so when it is more so than one that is, and not so when it is less so than one that is not (being
    # so is being so beyond some point, the same for both). Only a question alone, about one named, of one word said
    # of it; what was told of that one itself is left to the reasoning on kinds
    # (in the language the question reads in where something was told compared so, the one it seems in first)
    $first = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms -Letters
    $detected = $null
    foreach ($language in @(@($first) + @(Get-LambekAvailableLanguage | Where-Object { $_ -ne $first } | Sort-Object))) {
        if (-not $language -or -not (Get-LambekComparisonWord -Language $language)) { continue }
        $sentences = @(Split-LambekCategorySentence -Text $Text -Language $language)
        if ($sentences.Count -ne 1 -or -not $sentences[0].Question) { continue }
        $known = @(Get-LambekComparisonKnown -Language $language)
        if ($known.Count -eq 0) { continue }
        $ask = Read-LambekCategorySentence -Sentence $sentences[0].Text -Language $language -Question
        if (-not $ask -or $ask.Kind -ne 'askis' -or -not $ask.Individual -or $ask.Verb -or $ask.Quantifier) { continue }
        $atoms = @($ask.Predicate.Atoms)
        if ($atoms.Count -ne 1) { continue }
        # (the word as the reasoning on kinds keeps it, "op:fast" for one its dictionary does not know apart)
        $atom = "$($atoms[0])"
        $of = $atom -replace '^op:', ''
        # (and what was compared with its contrary: "plus petit" for "grand")
        $others = @(Get-LambekContraryOf -Word $of -Language $language)
        $compared = @($known | Where-Object { $_.Item.Of -eq $of -or $_.Item.Of -in $others })
        if ($compared.Count -gt 0) { $detected = $language; break }
    }
    if (-not $detected) { return $null }
    $who = "$($ask.Individual.Key)"
    $said = @(Get-LambekCategoryKnown -Language $detected | Where-Object {
            $_.Item.Kind -in 'is', 'isnot' -and $_.Item.Individual -and -not ($_.Item.PSObject.Properties['Default'] -and $_.Item.Default) -and
            @($_.Item.Predicate.Atoms).Count -eq 1 -and "$(@($_.Item.Predicate.Atoms)[0])" -eq $atom
        })
    if (@($said | Where-Object { "$($_.Item.Individual.Key)" -eq $who }).Count -gt 0) { return $null }
    # (the shortest way: to one said to be so, or from one said not to be)
    $ways = [System.Collections.Generic.List[object]]::new()
    foreach ($one in $said) {
        $other = "$($one.Item.Individual.Key)"
        $path = $(if ($one.Item.Kind -eq 'is') { Find-LambekComparisonPath -Known $compared -Of $of -From $who -To $other -Language $detected } else { Find-LambekComparisonPath -Known $compared -Of $of -From $other -To $who -Language $detected })
        if ($path) { $ways.Add([pscustomobject]@{ Kind = $one.Item.Kind; Path = $path; Said = $one }) }
    }
    $yes = @($ways | Where-Object Kind -EQ 'is' | Sort-Object { @($_.Path).Count } | Select-Object -First 1)
    $no = @($ways | Where-Object Kind -EQ 'isnot' | Sort-Object { @($_.Path).Count } | Select-Object -First 1)
    # (both: what was told cannot all be true, and that is for the reasoning on kinds to say)
    if (($yes.Count -gt 0) -eq ($no.Count -gt 0)) { return $null }
    $found = $(if ($yes.Count -gt 0) { $yes[0] } else { $no[0] })
    $shape = $(if ($yes.Count -gt 0) { 'is' } else { 'isnot' })
    $data = (Get-LambekCategoryVocabulary -Language $detected).Data
    # (said as the answers on kinds are: "Oui : Rex est grand.", "Nein.")
    $template = "$($data[$(if ($shape -eq 'is') { 'Yes' } else { 'No' })])"
    $sentence = Get-LambekCategorySentence -Item $ask -Shape $shape -Language $detected
    if (-not $template -or (-not $sentence -and $template -match '\{0\}')) { return $null }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(($template -f $sentence))
    if ($data['Because']) { $lines.Add($data['Because']) }
    $steps = @(Select-LambekComparisonOnce -Items @($found.Path) -Key { param($s) "$($s.Fact.Joined)|$($s.Fact.Text)|$(Get-LambekComparisonForm -Item $s.Item)" })
    $facts = @(@($steps | ForEach-Object { $_.Fact }) + @($found.Said.Fact))
    $shown = @{}
    foreach ($fact in $facts) {
        $line = "- $(Format-LambekFact -Fact $fact -Language $detected -Register 'vous' -Bare)"
        if (-not $shown.ContainsKey($line)) { $shown[$line] = $true; $lines.Add($line) }
    }
    # (a contrary the way goes through, said after what was told, from the dictionaries named)
    $contraries = @(Get-LambekComparisonContrary -Path $steps -Language $detected)
    foreach ($one in $contraries) { $lines.Add((Format-LambekComparisonContrary -Contrary $one -Language $detected)) }
    # (each step as the checker reads it, of the word asked; one told with the contrary, as it was told)
    Set-LambekLastProof -Facts $facts -Conclusion @(Get-LambekCategoryConclusion -Item $ask -Shape $shape) `
        -Forms @(@($steps | ForEach-Object { if ($_.PSObject.Properties['Turned']) { Get-LambekComparisonStepForm -Step $_ } else { (Get-LambekComparisonForm -Item $_.Item) -replace '^compare\((more|notmore|atleast|notatleast)\|[^|]*\|', "compare(`$1|$atom|" } }) + @("category($(Get-LambekCategorySignature -Item $found.Said.Item))")) `
        -Assumed @($contraries | ForEach-Object { $_.Form }) -AssumedFrom @($contraries | ForEach-Object { $_.From })
    return [pscustomobject]@{ Language = $detected; Reply = ($lines -join "`n"); Facts = @() }
}
