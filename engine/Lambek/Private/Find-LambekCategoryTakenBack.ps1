function Find-LambekCategoryTakenBack {
    param([object] $Premises, [object[]] $Items, [object[]] $Facts, [string] $Language)

    # What a correction takes back, among the things told before about the same one, each with the thing told now that
    # takes its place:
    #   "Tom n'est pas un chat" (said after "je me suis trompe", or with "pas un chat") takes back "Tom est un chat";
    #   "Tom est un chien" alone (after "en fait") takes back the last kind Tom was said to be, unless the dictionary
    #   says one of the two is a kind of the other ("Tom est un animal" stays: a chien is one).
    # Only sentences about someone are taken back, never a general rule
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $articles = @($data['Articles'] | Where-Object { $_ })
    $said = [System.Collections.Generic.List[object]]::new()
    $k = 0
    foreach ($entry in $Items) {
        if ($entry.Item.Kind.StartsWith('ask')) { continue }
        if ($entry.Sentence.PSObject.Properties['Correcting'] -and $entry.Sentence.Correcting -and $entry.Item.Individual) {
            $said.Add([pscustomobject]@{ Item = $entry.Item; Fact = $Facts[$k] })
        }
        $k++
    }
    $key = { param($item) (@($item.Predicate.Atoms) | ForEach-Object { "$_" }) -join ' ' }
    $before = @(for ($i = 0; $i -lt $Premises.Count; $i++) {
            $premise = $Premises[$i]
            if (-not $premise.Fact -or @($Facts | Where-Object { [object]::ReferenceEquals($_, $premise.Fact) }).Count -gt 0) { continue }
            if ($premise.Item.Kind -ne 'is' -or -not $premise.Item.Individual -or -not $premise.Item.Predicate) { continue }
            [pscustomobject]@{ Index = $i; Who = "$($premise.Item.Individual.Key)"; What = (& $key $premise.Item); Item = $premise.Item }
        })
    $dictionary = Get-LambekDictionary -Language $Language
    $related = {
        param([string] $one, [string] $other)
        if ($dictionary -isnot [LambekDictionary]) { return $false }
        foreach ($pair in @(@($one, $other), @($other, $one))) {
            if ($null -eq $script:CategoryCircles) { $script:CategoryCircles = @{} }
            $circle = "$Language`t$($pair[0])`t$($pair[1])"
            if (-not $script:CategoryCircles.ContainsKey($circle)) {
                $script:CategoryCircles[$circle] = $dictionary.Under($pair[0], $pair[1], $Language, 'n', $script:CategoryCircleSenses, $script:CategoryCircleHops)
            }
            # (a kind near the other, as the dictionary ranks kinds: "chien" is an "animal" two steps up; a "chat" is
            # no "groupe", five steps up through a sense of each that nobody means here)
            if ($script:CategoryCircles[$circle] -gt 0 -and $script:CategoryCircles[$circle] -le $script:CategoryCorrectionHops) { return $true }
        }
        return $false
    }
    $found = [System.Collections.Generic.List[object]]::new()
    $taken = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($one in @($said | ForEach-Object { "$($_.Item.Individual.Key)" } | Select-Object -Unique)) {
        $denied = @($said | Where-Object { "$($_.Item.Individual.Key)" -eq $one -and $_.Item.Kind -eq 'isnot' })
        $told = @($said | Where-Object { "$($_.Item.Individual.Key)" -eq $one -and $_.Item.Kind -eq 'is' })
        # (what one does is told in a sentence of another kind: nothing it says is a kind to take back)
        if ($told.Count -eq 0 -and $denied.Count -eq 0) { continue }
        $by = $(if ($told.Count -gt 0) { $told[0].Fact } else { $denied[0].Fact })
        if ($denied.Count -gt 0) {
            foreach ($no in $denied) {
                foreach ($old in @($before | Where-Object { $_.Who -eq $one -and $_.What -ceq (& $key $no.Item) })) {
                    if ($taken.Add($old.Index)) { $found.Add([pscustomobject]@{ Index = $old.Index; By = $by }) }
                }
            }
            continue
        }
        foreach ($yes in $told) {
            # (a kind takes back a kind; how one is, said with no article, takes back how that one was last said to be:
            # "Rex est noir", then "non, Rex est blanc")
            $isKind = @("$($yes.Item.Written.Predicate)".Trim() -split '\s+')[0] -in $articles
            $kinds = @($before | Where-Object {
                    $_.Who -eq $one -and $_.What -cne (& $key $yes.Item) -and
                    (@("$($_.Item.Written.Predicate)".Trim() -split '\s+')[0] -in $articles) -eq $isKind
                })
            for ($j = $kinds.Count - 1; $j -ge 0; $j--) {
                $old = $kinds[$j]
                if ($isKind -and (& $related $old.What (& $key $yes.Item))) { continue }
                if ($taken.Add($old.Index)) { $found.Add([pscustomobject]@{ Index = $old.Index; By = $yes.Fact }) }
                break
            }
        }
    }
    return $found.ToArray()
}
