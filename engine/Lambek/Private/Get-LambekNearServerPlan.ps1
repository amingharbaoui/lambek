function Get-LambekNearServerPlan {
    # The plan of a request whose server name is written wrong: read with the right name, and waiting on one question,
    # whose only choice sends the request written right (the person sees what is sent, and nothing runs before)
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Servers,

        [string[]] $Dependency = @(),

        [System.Collections.IDictionary] $Referent,

        [switch] $NoRecall,

        [switch] $Bare
    )

    $near = Find-LambekNearServer -Text $Text -Servers $Servers
    if (-not $near) { return $null }
    $fixed = [regex]::Replace($Text, "(?<![\p{L}\p{N}])$([regex]::Escape($near.Word))(?![\p{L}\p{N}])", $near.Server, 'IgnoreCase')
    $plan = Get-LambekTargetedPlan -Text $fixed -Dependency $Dependency -Referent $Referent -NoRecall:$NoRecall -Bare:$Bare
    if (-not $plan) { return $null }

    $plan.Original = $Text
    $step = @($plan.Steps | Where-Object { $_.Action })[0]
    $answer = (Get-LambekLexicon -Language $step.Language).Answer
    $question = $answer.NoSuchServer -f $near.Word, $near.Server
    $step.Status = 'NeedsInput'
    $step.Questions = @($question)
    $plan.Questions = @("Step $($step.Step): $question")
    $plan.Status = 'NeedsInput'
    $plan | Add-Member -NotePropertyName ServerQuestions -Force -NotePropertyValue @([pscustomobject]@{
            Server = $near.Server
            Step   = $step.Step
            Name   = ''
            Text   = $question
            Offers = @([ordered]@{ label = ($answer.YesServer -f $near.Server); value = ''; default = $true; say = $fixed; send = $true })
        })
    return $plan
}
