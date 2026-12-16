function Get-LambekBelief {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        # What the conversation believed before this turn: action -> probability
        [hashtable] $Belief,

        # The scores of this turn, one row per action (Get-LambekSignalRow)
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Rows,

        # Turns since the user last confirmed a plan
        [int] $Turns = 0
    )

    # A discrete Bayes filter (the forward step of an HMM), the analogue of Kalman for a state that is a category:
    # predict with a transition that mostly stays on the same action, then weigh by the calibrated likelihood of this turn.
    # A surprise (the turn's best action was nearly impossible before) is a new subject: the prior starts again.
    # Confidence fades with the turns since the last confirmation, like dead reckoning drifts
    $fusion = Get-LambekFusion
    $rows = @($Rows)
    if (-not $fusion -or $rows.Count -eq 0) { return $Belief }
    $actions = @($rows | ForEach-Object Action)
    $stay = 0.7 * [math]::Pow(0.8, [math]::Max(0, $Turns))
    $prior = @{}
    foreach ($action in $actions) {
        $before = 1.0 / $actions.Count
        if ($Belief -and $Belief.ContainsKey($action)) { $before = $Belief[$action] }
        $prior[$action] = $stay * $before + (1 - $stay) / $actions.Count
    }
    $likelihood = @{}
    foreach ($row in $rows) { $likelihood[$row.Action] = $fusion.Probability($fusion.Fuse($row.Values, $fusion.Weights, $true)) }

    # Innovation: the likeliest action of this turn had almost no prior belief
    $likeliest = @($likelihood.GetEnumerator() | Sort-Object @{ Expression = 'Value'; Descending = $true }, Name | Select-Object -First 1)[0].Name
    if ($prior[$likeliest] -lt 0.05) { foreach ($action in $actions) { $prior[$action] = 1.0 / $actions.Count } }

    $posterior = @{}
    $total = 0.0
    foreach ($action in $actions) { $posterior[$action] = $prior[$action] * $likelihood[$action]; $total += $posterior[$action] }
    if ($total -le 0) { return $Belief }
    foreach ($action in $actions) { $posterior[$action] = $posterior[$action] / $total }
    return $posterior
}
