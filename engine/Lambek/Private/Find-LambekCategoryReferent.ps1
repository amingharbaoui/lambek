function Find-LambekCategoryReferent {
    param([object[]] $Known, [string] $Gender, [string] $Number, [string] $Language)

    # The one told of last whose gender and number agree with these (none said agrees with any), among what was told
    # ({ Item, Fact }, oldest first); nobody when two told in the same sentence agree, or when nothing does
    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $null }
    $found = $null
    $from = $null
    for ($i = $Known.Count - 1; $i -ge 0; $i--) {
        $item = $Known[$i].Item
        if (-not $item -or -not $item.PSObject.Properties['Individual'] -or -not $item.Individual -or "$($item.Individual.Key)" -eq 'speaker') { continue }
        # (the gender and number of what is said of the one: its article, adjective or noun)
        $said = "$($item.Written.Predicate) $($item.Written.Object)".Trim()
        # (a noun with the gender its dictionary gives it, when the tagger guessed another: "Passagier" is masculine)
        $theirs = "|" + (@($(if ($said) { $model.ReadText($said) }) | ForEach-Object {
                    $feats = "$($_.Feats)"
                    if ("$($_.Upos)" -eq 'NOUN') {
                        $given = Get-LambekNounGender -Word "$($_.Form)" -Lemma "$($_.Lemma)" -Language $Language
                        if ($given) { $feats = $(if ($feats -match 'Gender=\w+') { $feats -replace 'Gender=\w+', "Gender=$given" } else { "$feats|Gender=$given" }) }
                    }
                    $feats
                }) -join '|') + "|"
        $other = @([regex]::Matches($theirs, '\|Gender=(\w+)\|') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        $plural = @([regex]::Matches($theirs, '\|Number=(\w+)\|') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        if ($Gender -and $other.Count -eq 1 -and $other[0] -ne $Gender) { continue }
        if ($Number -and $plural.Count -eq 1 -and $plural[0] -ne $Number) { continue }
        if ($null -eq $found) { $found = $item.Individual; $from = $Known[$i].Fact; continue }
        # (another one, agreeing too, told in the same sentence: which is not said)
        # (or in the same sentence told of both, "Rex en Max zijn honden": kept as two, told together)
        $group = { param($f) if ($f -and $f.PSObject.Properties['Group'] -and $f.Group) { "$($f.Group)" } else { '' } }
        $together = (& $group $Known[$i].Fact) -and (& $group $Known[$i].Fact) -eq (& $group $from)
        if (([object]::ReferenceEquals($Known[$i].Fact, $from) -or $together) -and "$($item.Individual.Key)" -ne "$($found.Key)") { return $null }
        break
    }
    return $found
}
