function Select-LambekByBelief {
    param([object[]] $Ranked, [hashtable] $Belief, [pscustomobject] $Evidence)

    # Between the first two actions, the one the conversation makes nine times more likely than the other
    $first = $Ranked[0].Action.Id
    $second = $Ranked[1].Action.Id
    if (-not $Belief.ContainsKey($first) -or -not $Belief.ContainsKey($second)) { return $null }
    $fusion = Get-LambekFusion
    $rows = @(Get-LambekSignalRow -Evidence $Evidence)
    $weight = @{}
    foreach ($row in $rows) { $weight[$row.Action] = $fusion.Probability($fusion.Fuse($row.Values, $fusion.Weights, $true)) }
    $a = $Belief[$first] * $weight[$first]
    $b = $Belief[$second] * $weight[$second]
    if ($a -ge 9 * $b -and $a -gt 0) { return $Ranked[0] }
    if ($b -ge 9 * $a -and $b -gt 0) { return $Ranked[1] }
    return $null
}
