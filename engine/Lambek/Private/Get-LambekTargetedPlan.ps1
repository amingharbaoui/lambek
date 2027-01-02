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

    $around = @{ Dependency = $Dependency; Referent = $Referent; NoRecall = $NoRecall; Bare = $Bare }
    $listed = Resolve-LambekServerList -Text $Text
    if ($listed) { return $listed }
    if (-not (Test-Path -LiteralPath $script:Inventory.Path -PathType Leaf)) { return (Get-LambekElsewherePlan -Text $Text @around) }
    $servers = @(Read-LambekInventory -Path $script:Inventory.Path)
    $target = Find-LambekServerTarget -Text $Text -Servers $servers
    # A server name written wrong ("LNX1" for LNX01): the request read with the server it is closest to, and asked
    # before anything ("I know no server LNX1. Did you mean LNX01?"); yes sends the request written right
    if (-not $target) {
        $near = Get-LambekNearServerPlan -Text $Text -Servers $servers @around
        if ($near) { return $near }
        return (Get-LambekElsewherePlan -Text $Text -Servers $servers @around)
    }
    # Only servers named ("LNX01", "sur WIN01 et LNX01"): Lambek asks what to do there, with a request that works as an
    # example, in the language of the conversation (a name alone says no language)
    if (-not $target.Rest.Trim()) {
        if (@($target.Servers).Count -eq 0) { return $null }
        $language = 'en'
        if ($script:LanguageHint -and $script:LanguageHint -in (Get-LambekAvailableLanguage)) { $language = $script:LanguageHint }
        $answer = (Get-LambekLexicon -Language $language).Answer
        $names = @($target.Servers.Name)
        $reply = $answer.WhatOnServer -f (Join-LambekServerName -Names $names -And $answer.And), $names[0]
        return (ConvertTo-LambekReplyPlan -Text $Text -Language $language -Reply $reply -Spoken)
    }

    # The request without the servers, read as any request (and never searched for servers again)
    $script:ReadingTargets = $true
    try {
        $plan = New-LambekPlan -Text $target.Rest -Dependency $Dependency -Referent $Referent -NoRecall:$NoRecall -Bare:$Bare
    }
    finally {
        $script:ReadingTargets = $false
    }
    if (@($plan.Steps | Where-Object { $_.Action }).Count -eq 0) { return $null }

    $plan | Add-Member -NotePropertyName Original -NotePropertyValue $Text -Force
    $ask = $target.Ask

    # Reading the audit log of servers ("show the log of LNX01") is done here, on this machine, where the log is: the
    # servers named are the ones whose entries are kept, and nothing is sent to them
    $acting = @($plan.Steps | Where-Object { $_.Action })
    if (-not $ask -and @($acting | Where-Object { $_.Output -ne 'audit' }).Count -eq 0) {
        foreach ($step in $acting) {
            $step.Parameters['Server'] = Get-LambekOneOrMany -Items ([object[]] @($target.Servers.Name))
            $null = Complete-LambekStep -Step $step
        }
        $plan.PlanHash = Get-LambekPlanHash -Steps $plan.Steps -Order $plan.Order
        return $plan
    }
    if ($ask) {
        $language = $plan.Steps[0].Language
        $answer = (Get-LambekLexicon -Language $language).Answer
        $question = $answer.WhichServer -f (Join-LambekServerName -Names @($servers.Name) -And $answer.And)
        foreach ($step in $plan.Steps | Where-Object { $_.Action }) {
            $step.Status = 'NeedsInput'
            $step.Questions = @($question) + @($step.Questions)
        }
        $plan.Status = 'NeedsInput'
    }
    return Set-LambekPlanTarget -Plan $plan -Servers @($target.Servers) -Said $target.Said
}
