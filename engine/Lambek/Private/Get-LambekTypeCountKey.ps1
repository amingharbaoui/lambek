function Get-LambekTypeCountKey {
    param([string] $Count, [string] $Type, [string] $Add = '')

    # A count as text, "o:0;s:1": for each base, even orders minus odd orders, zeros left out
    $total = @{}
    foreach ($part in @($Count, $Add)) {
        foreach ($item in $part -split ';' | Where-Object { $_ }) {
            $pair = $item -split ':'
            $total[$pair[0]] = $total[$pair[0]] + [int] $pair[1]
        }
    }
    if ($Type) {
        foreach ($simpleType in ConvertFrom-LambekType -Type $Type) {
            $sign = 1
            if ([math]::Abs($simpleType.Order) % 2 -eq 1) { $sign = -1 }
            $total[$simpleType.Base] = $total[$simpleType.Base] + $sign
        }
    }
    return (@($total.Keys | Where-Object { $total[$_] -ne 0 } | Sort-Object | ForEach-Object { "$($_):$($total[$_])" }) -join ';')
}
