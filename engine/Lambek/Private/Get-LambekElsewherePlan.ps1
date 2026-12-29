function Get-LambekElsewherePlan {
    # The plan of a request for another machine that is no server of the inventory ("show the processes on a remote
    # machine", "on WIN99"): read without that place, and never kept as if it were for this one. It waits on one
    # question: which server, when there are some; else whether to do it here, which yes says. Nothing when the request
    # names no other machine, or is not run on one (a script to write, a log Lambek keeps here)
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [AllowEmptyCollection()]
        [object[]] $Servers = @(),

        [string[]] $Dependency = @(),

        [System.Collections.IDictionary] $Referent,

        [switch] $NoRecall,

        [switch] $Bare
    )

    $place = Find-LambekOtherMachine -Text $Text
    if (-not $place -or -not $place.Rest) { return }
    $script:ReadingTargets = $true
    try { $plan = New-LambekPlan -Text $place.Rest -Dependency $Dependency -Referent $Referent -NoRecall:$NoRecall -Bare:$Bare }
    finally { $script:ReadingTargets = $false }
    $acting = @($plan.Steps | Where-Object { $_.Action })
    if ($acting.Count -eq 0 -or @($acting | Where-Object { (Get-LambekAction -Id $_.Action).Action['Output'] -ne 'command' }).Count -gt 0) { return }

    $answer = (Get-LambekLexicon -Language $acting[0].Language).Answer
    $names = @($Servers | ForEach-Object Name)
    $question = $(if ($names.Count -gt 0) { $answer.WhichServer -f (Join-LambekServerName -Names $names -And $answer.And) } else { $answer.OtherMachine -f $place.Said })
    foreach ($step in $acting) {
        $step.Status = 'NeedsInput'
        $step.Questions = @($question)
    }
    $plan.Status = 'NeedsInput'
    $plan.Questions = @("Step $($acting[0].Step): $question")
    $plan | Add-Member -NotePropertyName Original -NotePropertyValue $Text -Force
    foreach ($name in 'Suggestion', 'Proposal') { $plan.PSObject.Properties.Remove($name) }
    if ($names.Count -gt 0) { return Set-LambekPlanTarget -Plan $plan -Servers @() -Said $place.Said }
    $plan | Add-Member -NotePropertyName Suggestion -NotePropertyValue $place.Rest
    return $plan
}
