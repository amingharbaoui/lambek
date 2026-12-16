function Get-LambekEquationCheck {
    param([string] $Expression, [hashtable] $Values, [string] $Language)

    # "3x + 5 = 20" with x = 5: "3 x 5 + 5 = 20", each side worked out again; nothing when the sides differ
    $times = [char] 0x00D7
    $sides = @($Expression -split '=' | ForEach-Object { $_.Trim() })
    if ($sides.Count -ne 2) { return $null }
    $shown = foreach ($side in $sides) {
        foreach ($letter in $Values.Keys) {
            $put = "$($Values[$letter])"
            if ($put -match '[-/]') { $put = "($put)" }
            $pattern = "(?<![\p{L}])$([regex]::Escape($letter))(?![\p{L}])"
            $side = [regex]::Replace($side, "(?<=[\d)])\s*$pattern", " * $put")
            $side = [regex]::Replace($side, $pattern, $put)
        }
        $side
    }
    try {
        $left = [LambekMath]::Evaluate($shown[0]).Exact
        $right = [LambekMath]::Evaluate($shown[1]).Exact
    }
    catch { return $null }
    if ($left -ne $right) { return $null }
    $said = foreach ($side in $shown) {
        $side = ($side -replace '\s+', '' -replace '\*', " $times " -replace '(?<=[\d)])([+\-/])(?=[\d(])', ' $1 ').Trim()
        Format-LambekNumber -Number $side -Language $Language
    }
    return "$($said[0]) = $($said[1]) $([char] 0x2713)"
}
