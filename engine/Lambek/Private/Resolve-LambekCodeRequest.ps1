function Resolve-LambekCodeRequest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        # The plan the chat is about, when there is one
        [pscustomobject] $Plan
    )

    # Nothing here unless the message names one of the six languages
    $asked = Get-LambekCodeAsk -Text $Text
    if (-not $asked) { return $null }

    # "write a python script that deletes the .log files in C:\Temp": the task is read by the normal pipeline,
    # and only a plan that is ready and can be a program is answered here
    if ($asked.Inner) {
        $inner = New-LambekPlan -Text $asked.Inner
        if ($inner.Status -eq 'Ready') {
            $code = ConvertTo-LambekCode -Plan $inner -Language $asked.InnerLanguage
            if ($code.Unsupported.Count -eq 0) {
                return [pscustomobject]@{ Kind = 'new'; Plan = $inner; Answer = (Format-LambekCodeAnswer -Code $code -Plan $inner); Code = $code }
            }
        }
    }
    if (-not $asked.Language) { return $null }

    # "in python": about the plan of the chat. A plan that is code already changes its language the usual way
    if (-not $Plan) { return $null }
    $steps = @($Plan.Steps | Where-Object { $_.Action })
    if ($steps.Count -eq 0) { return $null }
    foreach ($step in $steps) {
        if ((Get-LambekAction -Id $step.Action).Action.Output -eq 'code') { return $null }
    }
    if ($Plan.Status -ne 'Ready') {
        $answer = (Get-LambekLexicon -Language $steps[0].Language).Answer
        return [pscustomobject]@{ Kind = 'explain'; Plan = $Plan; Answer = $answer.CodeNotReady; Code = $null }
    }
    $code = ConvertTo-LambekCode -Plan $Plan -Language $asked.Language
    return [pscustomobject]@{ Kind = 'explain'; Plan = $Plan; Answer = (Format-LambekCodeAnswer -Code $code -Plan $Plan); Code = $code }
}
