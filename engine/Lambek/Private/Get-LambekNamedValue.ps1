function Get-LambekNamedValue {
    param([string[]] $Names, [double[]] $Values)
    $named = [ordered]@{}
    for ($k = 0; $k -lt $Names.Count; $k++) { $named[$Names[$k]] = [math]::Round($Values[$k], 4) }
    return $named
}
