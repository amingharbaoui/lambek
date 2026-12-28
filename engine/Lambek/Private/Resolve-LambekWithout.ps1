function Resolve-LambekWithout {
    # "List the files in C:\Temp without deleting them": the plan of the request read without what is not to be done
    # (Split-LambekWithout). An order that only reads never does it, so it is kept as it is read. An order that changes
    # things is asked about: a copy may take the place of a file, and what must be left out is never decided for the user.
    # What is left with no action at all plans none: the verb after "without" was not the order. Nothing otherwise
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    $left = Split-LambekWithout -Text $Text
    if (-not $left) { return }
    $changes = { param($Action) $Action.Risk -ne 'low' -or @($Action['Writes']).Where({ $_ }).Count -gt 0 -or $Action['Output'] -eq 'code' }

    # (what is proposed in the place of a request not understood keeps what must not be done)
    $complete = {
        param($Plan)
        foreach ($name in 'Suggestion', 'Proposer') { $Plan.PSObject.Properties.Remove($name) }
        $nominal = Find-LambekNominalOrder -Text $Text -Language $left.Language
        if ($nominal) { $Plan | Add-Member -NotePropertyName Suggestion -NotePropertyValue $nominal }
        return $Plan
    }

    # (only for a request that opens with the verb of an action: "Paul a range sa chambre sans supprimer ses jeux" is told)
    $asked = ConvertTo-LambekBareRequest -Text $left.Text
    $request = ConvertTo-LambekRequest -Text $asked -Language $left.Language
    if (-not (Test-LambekActionVerb -Word "$(@($request.Words)[0])")) {
        # (its verb is not the order either: "instala sin crear un acceso directo" creates nothing)
        $whole = New-LambekPlan -Text $Text -NoRecall -Bare
        $own = @($request.Words | Where-Object { Test-LambekActionVerb -Word $_ })
        $taken = @($whole.Steps | Where-Object { $_.Action -and $_.Action -in @($left.Actions | ForEach-Object { $_.Id }) })
        if ($own.Count -gt 0 -or $taken.Count -eq 0) { return }
        # (and only when nothing is left to do: "nettoie C:\Temp sans supprimer les logs" is never cleaning it all)
        $rest = New-LambekPlan -Text $left.Text -Bare
        if (@($rest.Steps | Where-Object { $_.Action }).Count -eq 0) { return (& $complete $rest) }
        return
    }

    $plan = New-LambekPlan -Text $asked -Bare
    $steps = @($plan.Steps)
    if ($steps.Count -ne 1) { return }
    # (what is left not read for sure is not taken for an order: only its question is asked)
    if ($steps[0].Status -eq 'Ambiguous') { $steps[0].Status = 'Unknown'; $steps[0].Action = $null; $plan = ConvertTo-LambekPlan -Text $Text -Steps $steps }
    if (-not $steps[0].Action) { return (& $complete $plan) }
    $action = (Get-LambekAction -Id $steps[0].Action).Action
    if ($left.Sure -and -not (& $changes $action) -and @($left.Actions | Where-Object { -not (& $changes $_) }).Count -eq 0) { return $plan }

    $steps[0].Status = 'NeedsInput'
    $steps[0].Questions = @((Get-LambekLexicon -Language $steps[0].Language).ExclusionQuestion) + @($steps[0].Questions | Where-Object { $_ })
    foreach ($name in 'Script', 'Check') { if ($steps[0].PSObject.Properties[$name]) { $steps[0].$name = $null } }
    return (ConvertTo-LambekPlan -Text $Text -Steps $steps)
}
