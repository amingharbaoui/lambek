function Test-LambekRecoverable {
    # Whether everything a simulated plan would change can be brought back: each step that changes something does
    # it in a way its action keeps (to the trash)
    param([pscustomobject] $Plan, [pscustomobject] $Simulation)

    $changing = @($Simulation.Steps | Where-Object { $_.Count -gt 0 -and $_.Risk -ne 'low' })
    if ($changing.Count -eq 0) { return $false }
    return @($changing | Where-Object { -not (Test-LambekReversible -Step $Plan.Steps[$_.Step - 1]) }).Count -eq 0
}
