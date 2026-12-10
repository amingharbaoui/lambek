function Get-LambekTargetedPlan {
    <#
    .SYNOPSIS
        Plans a request that names servers of the inventory ("delete the .log files on WIN01"): the request is read
        without the servers, and the plan keeps them as its targets.
    .DESCRIPTION
        Without an inventory, or when the request names no server, nothing is returned and the request is read as
        before. A plan whose request, once the servers are set aside, asks for nothing to be done ("is WIN01 a
        server?") is not kept either: the words are read as they were written. The servers are part of the hash of
        the plan, so a yes given for some servers is never a yes for others. Which server is not said ("on the
        server"): every action waits, with the question and the servers there are.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [string[]] $Dependency = @(),

        [System.Collections.IDictionary] $Referent,

        [switch] $NoRecall,

        [switch] $Bare
    )

    if (-not (Test-Path -LiteralPath $script:Inventory.Path -PathType Leaf)) { return $null }
    $servers = @(Read-LambekInventory -Path $script:Inventory.Path)
    $target = Find-LambekServerTarget -Text $Text -Servers $servers
    if (-not $target -or -not $target.Rest.Trim()) { return $null }

    # The request without the servers, read as any request (and never searched for servers again)
    $script:ReadingTargets = $true
    try {
        $plan = New-LambekPlan -Text $target.Rest -Dependency $Dependency -Referent $Referent -NoRecall:$NoRecall -Bare:$Bare
    }
    finally {
        $script:ReadingTargets = $false
    }
    if (@($plan.Steps | Where-Object { $_.Action }).Count -eq 0) { return $null }

    $plan | Add-Member -NotePropertyName Targets -NotePropertyValue @($target.Servers) -Force
    $plan | Add-Member -NotePropertyName TargetSaid -NotePropertyValue $target.Said -Force
    $plan | Add-Member -NotePropertyName Original -NotePropertyValue $Text -Force

    Confirm-LambekTargetFolder -Plan $plan

    if ($target.Ask) {
        $language = $plan.Steps[0].Language
        $answer = (Get-LambekLexicon -Language $language).Answer
        $question = $answer.WhichServer -f (Join-LambekServerName -Names @($servers.Name) -And $answer.And)
        foreach ($step in $plan.Steps | Where-Object { $_.Action }) {
            $step.Status = 'NeedsInput'
            $step.Questions = @($question) + @($step.Questions)
        }
        $plan.Status = 'NeedsInput'
    }

    $plan.PlanHash = Get-LambekPlanHash -Steps $plan.Steps -Order $plan.Order -Targets @($target.Servers | ForEach-Object Name)
    return $plan
}

function Join-LambekServerName {
    # "WIN01", "WIN01 and LNX01", "WEB01, WEB02 and LNX01"
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Names,

        [Parameter(Mandatory)]
        [string] $And
    )

    if ($Names.Count -le 1) { return ($Names -join '') }
    return (($Names[0..($Names.Count - 2)] -join ', ') + " $And " + $Names[-1])
}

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
    $To | Add-Member -NotePropertyName Targets -NotePropertyValue @($From.Targets) -Force
    $To | Add-Member -NotePropertyName TargetSaid -NotePropertyValue $From.TargetSaid -Force
    Confirm-LambekTargetFolder -Plan $To
    $To.PlanHash = Get-LambekPlanHash -Steps $To.Steps -Order $To.Order -Targets $targets
    return $To
}

function Confirm-LambekTargetFolder {
    # Every folder a step names must be, on every server the plan is for, inside the folders Lambek may work in there
    # (Roots of the inventory) and outside the protected ones; a step that names one that is not waits, with what is
    # allowed on that server said. (A folder that holds a protected one is left to the server, which skips it when it
    # runs.) A step that names no folder is not judged here
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    $servers = @($Plan.Targets)
    foreach ($step in $Plan.Steps | Where-Object { $_.Action }) {
        $answer = (Get-LambekLexicon -Language $step.Language).Answer
        $action = (Get-LambekAction -Id $step.Action).Action
        $folders = @(foreach ($parameter in $action.Parameters) {
                if (@($parameter['Entities']) -notcontains 'path' -or -not $step.Parameters.Contains($parameter['Name'])) { continue }
                $value = ([string] $step.Parameters[$parameter['Name']]).TrimEnd('\', '/')
                # (a name alone, without a folder, is found by the server inside its own folders)
                if ($value -match '^[A-Za-z]:\\|^/') { $value }
            })
        $problems = @(foreach ($server in $servers) {
                $windows = $server.System -eq 'Windows'
                foreach ($folder in $folders) {
                    $inside = @($server.Roots | Where-Object { Test-LambekInsideFolder -Path $folder -Folder $_ -Windows:$windows })
                    $protected = @($server.Protected | Where-Object { Test-LambekInsideFolder -Path $folder -Folder $_ -Windows:$windows })
                    if ($inside.Count -eq 0) {
                        $answer.OutsideRoots -f $server.Name, (Join-LambekServerName -Names @($server.Roots) -And $answer.And)
                    }
                    elseif ($protected.Count -gt 0) {
                        $answer.InProtected -f $server.Name, $protected[0]
                    }
                }
            })
        if ($problems.Count -eq 0) { continue }
        $step.Status = 'NeedsInput'
        $step.Questions = @($problems) + @($step.Questions)
    }
    if ($Plan.Status -eq 'Ready' -and @($Plan.Steps | Where-Object { $_.Status -ne 'Ready' }).Count -gt 0) { $Plan.Status = 'NeedsInput' }
}
