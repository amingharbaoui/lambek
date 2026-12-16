function Get-LambekFusedMargin {
    param([LambekFusion] $Fusion, [object[]] $Rows, [string] $Winner, [bool[]] $Keep)

    # Fused scores with the satellites kept: the winner's lead over the best other action (negative when another wins)
    $weights = $Fusion.Blue($Keep)
    $scores = @($Rows | ForEach-Object { [pscustomobject]@{ Action = $_.Action; Score = $Fusion.Fuse($_.Values, $weights) } } | Sort-Object @{ Expression = 'Score'; Descending = $true }, Action)
    $mine = @($scores | Where-Object Action -EQ $Winner)[0].Score
    $other = @($scores | Where-Object Action -NE $Winner | Select-Object -First 1)
    $lead = 1.0
    if ($other.Count -gt 0) { $lead = $mine - $other[0].Score }
    return [pscustomobject]@{ Margin = $lead; Best = $scores[0].Action }
}
