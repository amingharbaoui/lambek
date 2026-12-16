function Get-LambekRemoteSimulation {
    # The simulation of a plan for servers: each server's endpoint pretends the steps with its own script and says
    # what they would touch. A server that cannot be reached, or refuses, is left out and said so: the others go on.
    # The plan can run when at least one server is ready and none of them found a step it cannot do
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [int] $TimeoutSeconds = 60
    )

    # (the servers the user left out are not asked: nothing will be done there, and the answer says so)
    $dropped = @(if ($Plan.PSObject.Properties['Dropped']) { $Plan.Dropped | ForEach-Object { [pscustomobject]@{ Name = $_; Status = 'Dropped'; Reason = '' } } })
    $servers = @(Get-LambekServerAnswer -Plan $Plan -Mode Simulate -LeftOut $dropped -TimeoutSeconds $TimeoutSeconds)
    $ready = @($servers | Where-Object Status -EQ 'Ready')
    # (with no server ready, every step says what each server answered)
    $asked = $(if ($ready.Count -gt 0) { $ready } else { $servers })
    $results = @(foreach ($number in $Plan.Order) {
            $step = $Plan.Steps[$number - 1]
            Send-LambekProgress -Stage 'Simulate' -Step $number -Percent (100 * [array]::IndexOf(@($Plan.Order), $number) / @($Plan.Order).Count)
            Get-LambekRemoteStepResult -Step $step -Servers $asked
        })
    $status = $(if ($ready.Count -eq 0 -or @($results | Where-Object Status -EQ 'Failed').Count -gt 0) { 'Failed' } else { 'Ready' })
    $state = Get-LambekHash -Text ((@($servers | Sort-Object Name | ForEach-Object { "$($_.Name)|$($_.Status)|$($_.Fingerprint)" })) -join "`n")
    return Get-LambekSimulationResult -Plan $Plan -Results $results -Status $status -StateHash $state -Adds $false -Servers $servers
}
