function Get-LambekTraceItem {
    param([pscustomobject] $Plan)

    if (-not $Plan.PSObject.Properties['Trace']) { return }
    foreach ($item in $Plan.Trace) {
        [ordered]@{ stage = $item.Stage; step = $item.Step; detail = $item.Detail; ms = $item.Milliseconds }
    }
}
