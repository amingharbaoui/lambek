function Copy-LambekPlanTarget {
    # A plan made from another one (a value changed, "delete them" after a list) is for the servers that one was for,
    # unless it names its own: it is never quietly for this machine instead
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $From,

        [Parameter(Mandatory)]
        [pscustomobject] $To
    )

    $targets = @(Get-LambekPlanTarget -Plan $From)
    if ($targets.Count -eq 0 -or @(Get-LambekPlanTarget -Plan $To).Count -gt 0 -or -not $To.PSObject.Properties['Order']) { return $To }
    # (with what was said for each server, and the servers left out)
    $values = [ordered]@{}
    if ($From.PSObject.Properties['ServerValues']) { $values = $From.ServerValues }
    $dropped = @()
    if ($From.PSObject.Properties['Dropped']) { $dropped = @($From.Dropped) }
    return Set-LambekPlanTarget -Plan $To -Servers @($From.Targets) -Said $From.TargetSaid -Values $values -Dropped $dropped
}
