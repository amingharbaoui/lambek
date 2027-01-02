function Get-LambekFirstReferent {
    # "le plus gros" after a list answers with one file by its name, and keeps the list in that order: "it" said next is
    # that one file, the first of the list, never the whole list. Nothing for a list in no order, or of a number said
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    $step = @($Plan.Steps | Where-Object { $_.Action }) | Select-Object -Last 1
    if (-not $step -or $step.Status -ne 'Ready' -or -not $step.Parameters -or -not $step.Parameters.Contains('Order') -or $step.Parameters.Contains('Count')) { return }
    $action = (Get-LambekAction -Id $step.Action).Action
    if ($action.Risk -ne 'low' -or @($action.Parameters | Where-Object { $_.Name -eq 'Count' }).Count -eq 0) { return }

    $parameters = [ordered]@{}
    foreach ($key in $step.Parameters.Keys) { $parameters[$key] = $step.Parameters[$key] }
    if ($parameters.Contains('Path')) { $parameters['Count'] = 1 }
    else {
        # (a list of every folder of the user: the file is said by its own folder)
        if (@(Get-LambekPlanTarget -Plan $Plan).Count -gt 0 -or @($Plan.Steps).Count -ne 1) { return }
        $shown = Invoke-LambekPlan -Plan $Plan -Simulate
        $first = @($shown.Steps | Where-Object { $_.PSObject.Properties['Affected'] } | ForEach-Object { $_.Affected } | Where-Object { $_ }) | Select-Object -First 1
        if ($shown.Status -ne 'Ready' -or -not $first) { return }
        $parameters = [ordered]@{ Path = (Split-Path -Path "$first" -Parent); Name = (Split-Path -Path "$first" -Leaf) }
    }
    [pscustomobject]@{ Number = 'singular'; Parameters = $parameters; Salience = 280; Step = $step.Step }
}
