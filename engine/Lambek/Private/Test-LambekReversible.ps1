function Test-LambekReversible {
    # Whether what a step changes can be brought back: its action says so, on the values it was given ("Reversible":
    # "!Permanent" for a deletion that goes to Lambek's trash)
    param([pscustomobject] $Step)

    if (-not $Step.Action) { return $false }
    $action = (Get-LambekAction -Id $Step.Action).Action
    return [bool] ($action.ContainsKey('Reversible') -and (Test-LambekCondition -Condition $action.Reversible -Parameters $Step.Parameters))
}
