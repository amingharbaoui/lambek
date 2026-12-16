function Get-LambekRemoteHashPart {
    # What the hash of a plan for servers holds besides its steps: each server, with the scripts it will run
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    if (-not $Plan.PSObject.Properties['ServerScripts']) { return @(Get-LambekPlanTarget -Plan $Plan) }
    return @(foreach ($name in $Plan.ServerScripts.Keys) {
            "${name}:$(Get-LambekHash -Text ((@($Plan.ServerScripts[$name]) | ForEach-Object { "$($_.Step):$($_.Script)" }) -join "`n"))"
        })
}
