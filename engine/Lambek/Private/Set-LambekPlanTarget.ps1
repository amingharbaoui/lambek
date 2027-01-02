function Set-LambekPlanTarget {
    # Makes a plan the plan of some servers: their names, the folders of each step checked against each server, the
    # exact script each server will run (with that server's trash, and the values said for that server alone), and
    # all of it in the hash of the plan. A server left out by the user stays a target of the plan (the plan is never
    # quietly one for this machine), but is given no script
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes a plan in memory, nothing on the system.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Servers,

        [string] $Said,

        # The values said for one server alone: server name -> "step|parameter" -> value
        [System.Collections.IDictionary] $Values = [ordered]@{},

        # The servers the user left out
        [string[]] $Dropped = @()
    )

    $Plan | Add-Member -NotePropertyName Targets -NotePropertyValue @($Servers) -Force
    $Plan | Add-Member -NotePropertyName TargetSaid -NotePropertyValue $Said -Force
    $Plan | Add-Member -NotePropertyName ServerValues -NotePropertyValue $Values -Force
    $Plan | Add-Member -NotePropertyName Dropped -NotePropertyValue @($Dropped) -Force
    Confirm-LambekTargetFolder -Plan $Plan

    $scripts = [ordered]@{}
    foreach ($server in @($Servers | Where-Object { $_.Name -notin $Dropped })) {
        $scripts[$server.Name] = @(foreach ($number in $Plan.Order) {
                $step = $Plan.Steps[$number - 1]
                if ($step.Status -ne 'Ready') { continue }
                $copy = $step.PSObject.Copy()
                $copy.Parameters = Get-LambekServerParameter -Plan $Plan -Step $step -Server $server.Name
                $copy = Complete-LambekStep -Step $copy -Trash (Get-LambekServerTrash -Server $server) -OnServer
                if ($copy.Output -ne 'command' -or -not $copy.Script) { continue }
                [ordered]@{ Step = $step.Step; Script = $copy.Script }
            })
    }
    $Plan | Add-Member -NotePropertyName ServerScripts -NotePropertyValue $scripts -Force
    $Plan.PlanHash = Get-LambekPlanHash -Steps $Plan.Steps -Order $Plan.Order -Targets @(Get-LambekRemoteHashPart -Plan $Plan)
    return $Plan
}
