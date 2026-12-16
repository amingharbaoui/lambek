function Get-LambekPlanStructure {
    param([pscustomobject] $Plan)

    # What the plan means, without its words: its actions and the parameters each one has
    $structure = foreach ($step in $Plan.Steps) {
        if (-not $step.Action) { continue }
        $step.Action
        foreach ($name in $step.Parameters.Keys) { "$($step.Action):$name" }
    }
    return [string[]] @($structure)
}
