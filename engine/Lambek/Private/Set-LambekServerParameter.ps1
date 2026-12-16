function Set-LambekServerParameter {
    <#
    .SYNOPSIS
        Answers a question of a plan for one of its servers: a value for that server alone, or the server left out.
    .DESCRIPTION
        "On WIN01, which folder?": the folder said is kept for WIN01 alone, the other servers keep theirs; no value
        leaves WIN01 out (nothing will be done there, and the answer says so). Everything is checked again, so a
        folder that does not fit WIN01 either asks again. Returns a new plan; the one given is not changed.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Returns a new plan in memory and changes nothing on the system.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [string] $Server,

        [Parameter(Mandatory)]
        [int] $Step,

        [Parameter(Mandatory)]
        [string] $Name,

        [AllowNull()]
        [AllowEmptyString()]
        [string] $Value
    )

    if ($Server -notin @(Get-LambekPlanTarget -Plan $Plan)) { throw "$Server is not a server of this plan." }
    $values = [ordered]@{}
    if ($Plan.PSObject.Properties['ServerValues']) {
        foreach ($known in $Plan.ServerValues.Keys) {
            $values[$known] = [ordered]@{}
            foreach ($key in $Plan.ServerValues[$known].Keys) { $values[$known][$key] = $Plan.ServerValues[$known][$key] }
        }
    }
    $dropped = [System.Collections.Generic.List[string]]::new()
    if ($Plan.PSObject.Properties['Dropped']) { foreach ($known in $Plan.Dropped) { $dropped.Add($known) } }

    if ([string]::IsNullOrWhiteSpace($Value)) {
        if (-not $dropped.Contains($Server)) { $dropped.Add($Server) }
    }
    else {
        $action = (Get-LambekAction -Id $Plan.Steps[$Step - 1].Action).Action
        $definition = @($action.Parameters | Where-Object { $_.Name -eq $Name })[0]
        if (-not $definition) { throw "Action $($action.Id) has no parameter '$Name'." }
        if (-not $values.Contains($Server)) { $values[$Server] = [ordered]@{} }
        $values[$Server]["$Step|$Name"] = ConvertFrom-LambekInput -Parameter $definition -Value $Value
        [void] $dropped.Remove($Server)
    }

    # The plan as it was before its servers, checked again with what each server was told
    $copy = $Plan.PSObject.Copy()
    $copy.Steps = @($Plan.Steps | ForEach-Object { $_.PSObject.Copy() })
    return Set-LambekPlanTarget -Plan $copy -Servers @($Plan.Targets) -Said $Plan.TargetSaid -Values $values -Dropped $dropped.ToArray()
}
