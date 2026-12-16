function Get-LambekWhyHeld {
    # Everything told, here and before, once each
    $told = @((Get-LambekTold).ToArray())
    $here = @($told | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
    return @(@((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $here }) + @($told))
}
