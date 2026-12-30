function Test-LambekToldKnown {
    # Whether what was told answers a question by the logic of what is told (Get-LambekToldAnswer): it goes before the
    # reading of the world, and says it in the words it was told in
    param([pscustomobject] $Asked)

    if (-not $Asked) { return $false }
    if ($Asked.PSObject.Properties['Kind'] -and $Asked.Kind) { return $true }
    $facts = @((Get-LambekTold).ToArray()) + @((Get-LambekToldJournal).ToArray() | Where-Object { -not ($_.PSObject.Properties['Replaced'] -and $_.Replaced) })
    if ($facts.Count -eq 0) { return $false }
    return @(Find-LambekTold -Asked $Asked -Facts @(Get-LambekDeduced -Facts $facts)).Count -gt 0
}
