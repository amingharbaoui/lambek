function Get-LambekRoundNumber {
    param([double] $Value)

    # The nearest of 1, 2 or 5 times a power of ten, on a logarithmic scale
    if ($Value -le 0) { return 0 }
    $power = [math]::Pow(10, [math]::Floor([math]::Log10($Value)))
    $best = $power
    foreach ($step in 1, 2, 5, 10) {
        if ([math]::Abs([math]::Log($Value / ($step * $power))) -lt [math]::Abs([math]::Log($Value / $best))) { $best = $step * $power }
    }
    return $best
}
