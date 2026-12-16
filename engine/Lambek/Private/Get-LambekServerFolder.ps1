function Get-LambekServerFolder {
    # The folder a plan works in on one server: the first folder its first step names there (said, or the only one of
    # that server); nothing when it names none
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [string] $Server
    )

    $step = @($Plan.Steps | Where-Object { $_.Action })[0]
    if (-not $step) { return $null }
    $parameters = Get-LambekServerParameter -Plan $Plan -Step $step -Server $Server
    foreach ($parameter in (Get-LambekAction -Id $step.Action).Action.Parameters) {
        if (@($parameter['Entities']) -contains 'path' -and $parameters.Contains($parameter['Name'])) { return [string] $parameters[$parameter['Name']] }
    }
    return $null
}
