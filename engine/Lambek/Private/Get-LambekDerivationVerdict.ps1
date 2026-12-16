function Get-LambekDerivationVerdict {
    param(
        [object] $Derivation,
        # (what is told now and not kept yet, as entries {Fact; Item}: a correction, read with what is still told)
        [object[]] $Extra
    )

    # What a conclusion of a comparison or of a belief is now, worked out again by the part that answered it from what
    # is still told: true, false, both or none (Get-LambekVerdict)
    $check = $Derivation.Check
    if ($check.Kind -eq 'compare') {
        $ask = $check.Ask
        $all = @(@(Get-LambekComparisonKnown -Language $check.Language) + @($Extra | Where-Object { $_ -and $_.Item.Kind -in 'compare', 'dated' }))
        $equal = [bool] ($ask.PSObject.Properties['Equal'] -and $ask.Equal)
        $yes = Find-LambekComparisonPath -Known $all -Of $ask.Of -From "$($ask.Greater.Key)" -To "$($ask.Smaller.Key)" -Strict:(-not $equal) -Language $check.Language
        $no = $(if ("$($ask.Of)".StartsWith('time:')) { $null } else { Find-LambekComparisonPath -Known $all -Of $ask.Of -From "$($ask.Smaller.Key)" -To "$($ask.Greater.Key)" -Strict:$equal -Language $check.Language })
        return Get-LambekVerdict -For ([bool] $yes) -Against ([bool] $no)
    }
    if ($check.Kind -eq 'count') {
        return Resolve-LambekCountQuestion -Ask $check.Ask -Language $check.Language -Check
    }
    if ($check.Kind -eq 'number') {
        # (counted again from everything still held, as the question was answered: the same number holds, another one
        # says the contrary, none is not known)
        $told = @((Get-LambekTold).ToArray())
        $here = @($told | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
        $before = @((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $here })
        $all = @(Get-LambekDeduced -Facts (@($told) + @($before)))
        $again = Get-LambekCountAnswer -Asked $check.Asked -Facts (@($before) + @($all | Where-Object { $before -notcontains $_ })) -Language $check.Language -Register $check.Register -Check
        if (-not $again) { return 'none' }
        return $(if ("$again" -ceq "$($check.Said)") { 'true' } else { 'false' })
    }
    if ($check.Kind -eq 'exist') {
        $again = Get-LambekExistAnswer -Noun $check.Noun -Language $check.Language -Check
        if (-not $again) { return 'none' }
        return $(if ("$again" -ceq "$($check.Said)") { 'true' } else { 'false' })
    }
    if ($check.Kind -eq 'belief') {
        return Resolve-LambekCategoryBelief -Items @($check.Entry) -Known @(Get-LambekCategoryKnown -Language $check.Language) -Language $check.Language -Check
    }
    return 'none'
}
