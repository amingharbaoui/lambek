function Get-LambekPlanTarget {
    # The names of the servers a plan is for; none for a plan for this machine
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    if (-not $Plan.PSObject.Properties['Targets']) { return @() }
    return @($Plan.Targets | ForEach-Object Name)
}
