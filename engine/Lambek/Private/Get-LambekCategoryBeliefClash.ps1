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
