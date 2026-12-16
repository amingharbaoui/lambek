function Resolve-LambekFollowUp {
    <#
    .SYNOPSIS
        Reads a message about an existing plan: edit its nodes, explain it, run it, or start a new plan.
    .EXAMPLE
        Resolve-LambekFollowUp -Plan $plan -Text 'use .tmp instead'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [PSTypeName('Lambek.Plan')]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [ValidateLength(1, 4000)]
        [string] $Text,

        # The node selected in the app, used when the text names no step
        [ValidateRange(0, 1000)]
        [int] $Step = 0
    )

    # The turn itself, then what the conversation is about now: the plan carries its referents to the next turn
    $turn = Resolve-LambekTurn -Plan $Plan -Text $Text -Step $Step
    if ($turn.Plan -and -not [object]::ReferenceEquals($turn.Plan, $Plan)) {
        $turn.Plan = Add-LambekConversation -Plan $turn.Plan -Previous $Plan
        # A request understood right after one that was not may be the same request said another way
        if ($turn.Kind -eq 'new') { Add-LambekRephrased -Plan $turn.Plan -Previous $Plan }
        # The words not understood before stay with the conversation: the plan that runs may say what they meant
        $unresolved = @(Get-LambekUnresolved -Plan $Plan)
        if ($unresolved.Count -gt 0 -and -not $turn.Plan.PSObject.Properties['Unresolved']) {
            $turn.Plan | Add-Member -NotePropertyName Unresolved -NotePropertyValue $unresolved
        }
    }
    return $turn
}
