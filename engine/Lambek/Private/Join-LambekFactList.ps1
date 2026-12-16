function Join-LambekFactList {
    param([string[]] $Items, [string] $And)
    $Items = @($Items | Where-Object { $_ })
    if ($Items.Count -le 1) { return "$($Items -join '')" }
    return (($Items[0..($Items.Count - 2)]) -join ', ') + " $And " + $Items[-1]
}
