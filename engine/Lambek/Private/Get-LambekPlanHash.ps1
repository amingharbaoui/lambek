function Get-LambekPlanHash {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object[]] $Steps,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [int[]] $Order,

        # The servers it is for (none: this machine), so a yes for some servers is never a yes for others
        [string[]] $Targets = @()
    )

    # Every step in execution order: number, card hash, and exact script; then the servers, when there are some
    $parts = @(foreach ($number in $Order) {
            $step = $Steps[$number - 1]
            "$($step.Step):$($step.Action):$($step.CardHash):$($step.Script)"
        })
    if ($Targets.Count -gt 0) { $parts += "servers:$($Targets -join ',')" }

    return Get-LambekHash -Text ($parts -join "`n")
}
