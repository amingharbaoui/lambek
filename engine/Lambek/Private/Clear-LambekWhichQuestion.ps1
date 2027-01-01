function Clear-LambekWhichQuestion {
    # The plan with "which file exactly?" answered for a step, as a new plan: "all of them" gives no value to keep
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [int] $Step
    )

    $settled = $Plan.Steps[$Step - 1].PSObject.Copy()
    $asked = @((Get-LambekAction -Id $settled.Action).Action.Which.Question.Values)
    $settled.Questions = @($settled.Questions | Where-Object { $_ -notin $asked })
    $copy = $Plan.PSObject.Copy()
    $copy.Steps = @(for ($i = 0; $i -lt $Plan.Steps.Count; $i++) { if ($i -eq $Step - 1) { $settled } else { $Plan.Steps[$i] } })
    return $copy
}
