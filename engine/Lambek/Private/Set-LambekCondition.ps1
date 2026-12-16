function Set-LambekCondition {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes an object in memory only.')]
    [CmdletBinding()]
    param(
        # What holds when the condition does: "je prends le bus"
        [Parameter(Mandatory)]
        [pscustomobject] $Statement,

        # The condition: "il pleut"
        [Parameter(Mandatory)]
        [pscustomobject] $Condition
    )

    # "s'il pleut, je prends le bus" is one thing told: a rule. It keeps what it says when it holds (Then), and its key
    # is the condition and that together: if(cond(...), then(...)). It is never a thing told on its own
    $key = { param($fact) if ($fact.PSObject.Properties['Core'] -and $fact.Core) { "$($fact.Core)" } else { "$($fact.Form)|" } }
    $then = & $key $Statement
    $if = Get-LambekCoreTermOf -Core (& $key $Condition)
    if ($Condition.PSObject.Properties['Negated'] -and $Condition.Negated) { $if = "not($if)" }
    $Statement | Add-Member -NotePropertyName Condition -NotePropertyValue $Condition -Force
    $Statement | Add-Member -NotePropertyName Then -NotePropertyValue $then -Force
    $Statement | Add-Member -NotePropertyName ThenForm -NotePropertyValue "$($Statement.Form)" -Force
    $Statement | Add-Member -NotePropertyName Core -NotePropertyValue "if(cond($if), then($(Get-LambekCoreTermOf -Core $then)))|$(Get-LambekCoreDayOf -Core $then)" -Force
    $Statement.Form = "if($($Condition.Form), $($Statement.Form))"
}
