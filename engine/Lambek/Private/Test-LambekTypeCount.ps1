function Test-LambekTypeCount {
    param([System.Collections.Generic.List[object]] $SimpleTypes)

    $count = @{}
    foreach ($simpleType in $SimpleTypes) {
        $sign = 1
        if ([math]::Abs($simpleType.Order) % 2 -eq 1) { $sign = -1 }
        $count[$simpleType.Base] = $count[$simpleType.Base] + $sign
    }
    foreach ($base in $count.Keys) {
        $expected = 0
        if ($base -eq 's') { $expected = 1 }
        if ($count[$base] -ne $expected) { return $false }
    }
    return $count.ContainsKey('s')
}
