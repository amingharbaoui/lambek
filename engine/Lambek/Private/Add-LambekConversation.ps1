function Add-LambekConversation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [pscustomobject] $Previous
    )

    # What was said before loses half its weight at each turn; what this plan is about comes in at full weight
    $older = @()
    if ($Previous) {
        $before = @(Get-LambekConversationReferent -Plan $Previous)
        $older = @($before | ForEach-Object {
                [pscustomobject]@{ Number = $_.Number; Parameters = $_.Parameters; Salience = $_.Salience / 2; Step = 0 }
            })
    }
    $all = @(@(Get-LambekPlanReferent -Plan $Plan) + $older | Sort-Object @{ Expression = 'Salience'; Descending = $true } | Select-Object -First 10)
    $Plan | Add-Member -NotePropertyName Conversation -NotePropertyValue $all -Force
    return $Plan
}
