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
    # A server name written wrong ("LNX1" for LNX01): the request read with the server it is closest to, and asked
    # before anything ("I know no server LNX1. Did you mean LNX01?"); yes sends the request written right
    if (-not $target) { return (Get-LambekNearServerPlan -Text $Text -Servers $servers -Dependency $Dependency -Referent $Referent -NoRecall:$NoRecall -Bare:$Bare) }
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

function Find-LambekNearServer {
    # A word written like a server name (letters and a number) that is no server of the inventory, and the server it
    # stands for: the same letters and number but for zeros ("LNX1" for LNX01), or one letter off ("WN01" for WIN01).
    # Nothing when there is none. A word of a path is never one
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Servers
    )

    $plain = { param($word) $word.ToUpperInvariant() -replace '(?<=\D)0+(?=\d)', '' }
    foreach ($chunk in [regex]::Matches($Text, '\S+')) {
        if ($chunk.Value -match '[\\/:]') { continue }
        $word = $chunk.Value -replace '^[\p{P}\p{S}]+|[\p{P}\p{S}]+$', ''
        if ($word.Length -lt 3 -or $word -notmatch '\d' -or $word -notmatch '\p{L}' -or @($Servers.Name) -contains $word) { continue }
        $best = $null
        foreach ($server in $Servers) {
            if ((& $plain $word) -eq (& $plain $server.Name)) { $best = $server.Name; break }
            if (-not $best -and (Measure-LambekEditDistance -Source $word.ToUpperInvariant() -Target $server.Name.ToUpperInvariant()).Distance -eq 1) { $best = $server.Name }
        }
        if ($best) { return [pscustomobject]@{ Word = $word; Server = $best } }
    }
}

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
                $copy = Complete-LambekStep -Step $copy -Trash (Get-LambekServerTrash -Server $server)
                if ($copy.Output -ne 'command' -or -not $copy.Script) { continue }
                [ordered]@{ Step = $step.Step; Script = $copy.Script }
            })
    }
    $Plan | Add-Member -NotePropertyName ServerScripts -NotePropertyValue $scripts -Force
    $Plan.PlanHash = Get-LambekPlanHash -Steps $Plan.Steps -Order $Plan.Order -Targets @(Get-LambekRemoteHashPart -Plan $Plan)
    return $Plan
}

function Get-LambekServerParameter {
    # The parameters of a step on one server: those of the step, with the values said for that server alone in their
    # place ("on WIN01, C:\LambekLab" while the others keep /srv/lambek-lab)
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [pscustomobject] $Step,

        [Parameter(Mandatory)]
        [string] $Server
    )

    $parameters = [ordered]@{}
    foreach ($key in $Step.Parameters.Keys) { $parameters[$key] = $Step.Parameters[$key] }
    # (first the folder Lambek took itself, the only one of that server; then what was said for that server)
    foreach ($table in 'AutoValues', 'ServerValues') {
        if (-not $Plan.PSObject.Properties[$table] -or -not $Plan.$table.Contains($Server)) { continue }
        $own = $Plan.$table[$Server]
        foreach ($key in @($own.Keys)) {
            $where = $key -split '\|', 2
            if ([int] $where[0] -eq $Step.Step) { $parameters[$where[1]] = $own[$key] }
        }
    }
    # (on a Windows server, a folder written with / is the same folder: C:/LambekLab is C:\LambekLab)
    $target = @($Plan.Targets | Where-Object { $_.Name -eq $Server })[0]
    if ($target -and $target.System -eq 'Windows' -and $Step.Action) {
        foreach ($parameter in (Get-LambekAction -Id $Step.Action).Action.Parameters) {
            $name = $parameter['Name']
            if (@($parameter['Entities']) -contains 'path' -and $parameters.Contains($name) -and ([string] $parameters[$name]) -match '^[A-Za-z]:/') {
                $parameters[$name] = ([string] $parameters[$name]).Replace('/', '\')
            }
        }
    }
    return $parameters
}

function Get-LambekServerTrash {
    # Lambek's trash on a server, as the inventory says it (the endpoint of the server is set up with the same folder)
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Server
    )

    if ($Server.PSObject.Properties['Trash'] -and $Server.Trash) { return $Server.Trash }
    if ($Server.System -eq 'Windows') { return 'C:\ProgramData\Lambek\trash' }
    return '/var/lib/lambek/trash'
}

function Get-LambekRemoteHashPart {
    # What the hash of a plan for servers holds besides its steps: each server, with the scripts it will run
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    if (-not $Plan.PSObject.Properties['ServerScripts']) { return @(Get-LambekPlanTarget -Plan $Plan) }
    return @(foreach ($name in $Plan.ServerScripts.Keys) {
            "${name}:$(Get-LambekHash -Text ((@($Plan.ServerScripts[$name]) | ForEach-Object { "$($_.Step):$($_.Script)" }) -join "`n"))"
        })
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
    # (with what was said for each server, and the servers left out)
    $values = [ordered]@{}
    if ($From.PSObject.Properties['ServerValues']) { $values = $From.ServerValues }
    $dropped = @()
    if ($From.PSObject.Properties['Dropped']) { $dropped = @($From.Dropped) }
    return Set-LambekPlanTarget -Plan $To -Servers @($From.Targets) -Said $From.TargetSaid -Values $values -Dropped $dropped
}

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

function Confirm-LambekTargetFolder {
    # Every folder a step names must be, on every server the plan is for, a folder of that server's system, inside
    # the folders Lambek may work in there (Roots of the inventory) and outside the protected ones. A server where it
    # is not gets its own question, asked in the chat one after the other ("On WIN01, which folder? /srv/lambek-lab
    # is a Linux path and WIN01 is a Windows server."), with the folders of that server and "nothing on WIN01" to
    # choose from; the other servers keep the folder said. (A folder that holds a protected one is left to the server,
    # which skips it when it runs.) A step that names no folder is not judged here. Checking again starts from the
    # state of each step before its servers, so an answer that fits takes the question away
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    $dropped = @()
    if ($Plan.PSObject.Properties['Dropped']) { $dropped = @($Plan.Dropped) }
    $servers = @($Plan.Targets | Where-Object { $_.Name -notin $dropped })
    if (-not $Plan.PSObject.Properties['Untargeted']) { $Plan | Add-Member -NotePropertyName Untargeted -NotePropertyValue $Plan.Status -Force }
    # (the questions of the plan that are not those of a step, a loop between steps, stay)
    if (-not $Plan.PSObject.Properties['UntargetedQuestions']) {
        $Plan | Add-Member -NotePropertyName UntargetedQuestions -NotePropertyValue @($Plan.Questions | Where-Object { $_ -notmatch '^Step \d+: ' }) -Force
    }
    $questions = [System.Collections.Generic.List[object]]::new()
    $auto = [ordered]@{}
    $Plan | Add-Member -NotePropertyName AutoValues -NotePropertyValue $auto -Force

    foreach ($step in $Plan.Steps | Where-Object { $_.Action }) {
        # (the step as it was before its servers)
        if ($step.PSObject.Properties['Untargeted']) {
            $step.Status = $step.Untargeted.Status
            $step.Questions = @($step.Untargeted.Questions)
        }
        else {
            $step | Add-Member -NotePropertyName Untargeted -NotePropertyValue ([pscustomobject]@{ Status = $step.Status; Questions = @($step.Questions) }) -Force
        }
        $answer = (Get-LambekLexicon -Language $step.Language).Answer
        $action = (Get-LambekAction -Id $step.Action).Action
        $named = @($action.Parameters | Where-Object { @($_['Entities']) -contains 'path' } | ForEach-Object { $_['Name'] })

        # No folder said, for an action that works in one folder ("list the files on LNX01"): a server never works
        # where its endpoint happens to run. A server with one folder Lambek may work in gets that one, and the answer
        # says it; a server with several is asked which, with them to choose from
        if ($named.Count -eq 1 -and -not $step.Parameters.Contains($named[0])) {
            $name = $named[0]
            $key = "$($step.Step)|$name"
            foreach ($server in $servers) {
                $said = $Plan.PSObject.Properties['ServerValues'] -and $Plan.ServerValues.Contains($server.Name) -and $Plan.ServerValues[$server.Name].Contains($key)
                if ($said) { continue }
                if (@($server.Roots).Count -eq 1) {
                    if (-not $auto.Contains($server.Name)) { $auto[$server.Name] = [ordered]@{} }
                    $auto[$server.Name][$key] = @($server.Roots)[0]
                    continue
                }
                $offers = @(foreach ($root in @($server.Roots)) { [ordered]@{ label = $root; value = $root; default = $false } }) +
                @([ordered]@{ label = ($answer.NothingOn -f $server.Name); value = ''; default = $true })
                $questions.Add([pscustomobject]@{
                        Server = $server.Name
                        Step   = $step.Step
                        Name   = $name
                        Text   = "$($answer.WhichFolderOn -f $server.Name) $($answer.FoldersThere -f $server.Name, (Join-LambekServerName -Names @($server.Roots) -And $answer.And))"
                        Offers = $offers
                    })
            }
            # (the step no longer waits for the folder: each server has its own, or is asked for it)
            $definition = @($action.Parameters | Where-Object { $_['Name'] -eq $name })[0]
            $asked = $null
            if ($definition.ContainsKey('Question')) { $asked = $(if ($definition.Question.ContainsKey($step.Language)) { $definition.Question[$step.Language] } else { $definition.Question['en'] }) }
            $probe = [ordered]@{}
            foreach ($known in $step.Parameters.Keys) { $probe[$known] = $step.Parameters[$known] }
            $probe[$name] = 'x'
            $left = @($step.Questions | Where-Object { $_ -ne $asked })
            if ((Get-LambekMissingParameter -Action $action -Parameters $probe -Language $step.Language).Missing.Count -eq 0 -and $left.Count -eq 0 -and $step.Status -eq 'NeedsInput') {
                $step.Status = 'Ready'
                # (what the step is, read from the values of its first server: what it outputs, reads and writes)
                $first = @($servers | Where-Object { (Get-LambekServerParameter -Plan $Plan -Step $step -Server $_.Name).Contains($name) })[0]
                if ($first) {
                    $copy = $step.PSObject.Copy()
                    $copy.Parameters = Get-LambekServerParameter -Plan $Plan -Step $step -Server $first.Name
                    $copy = Complete-LambekStep -Step $copy -Trash (Get-LambekServerTrash -Server $first)
                    $step.Output = $copy.Output
                    $step.Reads = $copy.Reads
                    $step.Writes = $copy.Writes
                }
            }
            $step.Questions = $left
        }

        foreach ($server in $servers) {
            $windows = $server.System -eq 'Windows'
            $parameters = Get-LambekServerParameter -Plan $Plan -Step $step -Server $server.Name
            foreach ($name in $named) {
                if (-not $parameters.Contains($name)) { continue }
                $folder = ([string] $parameters[$name]).Trim().TrimEnd('\', '/')
                if (-not $folder) { continue }
                # (C:\ and C:/ and \\share are Windows, / is Linux; anything else is not a full path, and a server never
                # guesses where a name alone is: it would be where its endpoint happens to run)
                $style = $(if ($folder -match '^[A-Za-z]:([\\/]|$)|^\\\\') { 'Windows' } elseif ($folder -match '^/') { 'Linux' } else { $null })
                $why = $null
                if ($folder -match '(^|[\\/])\.\.([\\/]|$)') { $why = $answer.Climbs -f $server.Name, $folder }
                elseif (-not $style) { $why = $answer.NotFull -f $server.Name, $folder, @($server.Roots)[0] }
                elseif ($style -ne $server.System) { $why = $answer.OtherSystem -f $server.Name, $folder, $style, $server.System }
                else {
                    $inside = @($server.Roots | Where-Object { Test-LambekInsideFolder -Path $folder -Folder $_ -Windows:$windows })
                    $protected = @($server.Protected | Where-Object { Test-LambekInsideFolder -Path $folder -Folder $_ -Windows:$windows })
                    if ($inside.Count -eq 0) { $why = $answer.OnlyIn -f $server.Name, (Join-LambekServerName -Names @($server.Roots) -And $answer.And) }
                    elseif ($protected.Count -gt 0) { $why = $answer.IsProtected -f $server.Name, $protected[0] }
                }
                if (-not $why) { continue }
                $offers = @(foreach ($root in @($server.Roots)) { [ordered]@{ label = $root; value = $root; default = $false } }) +
                @([ordered]@{ label = ($answer.NothingOn -f $server.Name); value = ''; default = $true })
                $questions.Add([pscustomobject]@{
                        Server = $server.Name
                        Step   = $step.Step
                        Name   = $name
                        Text   = "$($answer.WhichFolderOn -f $server.Name) $why"
                        Offers = $offers
                    })
                break
            }
        }
    }

    # One question at a time, on its step: the next one comes once this one is answered
    $Plan | Add-Member -NotePropertyName ServerQuestions -NotePropertyValue $questions.ToArray() -Force
    if ($questions.Count -gt 0) {
        $first = $questions[0]
        $step = $Plan.Steps[$first.Step - 1]
        $step.Status = 'NeedsInput'
        $step.Questions = @($first.Text) + @($step.Questions)
    }
    $Plan.Questions = @(foreach ($step in $Plan.Steps) { foreach ($question in @($step.Questions)) { "Step $($step.Step): $question" } }) + @($Plan.UntargetedQuestions)
    # (a plan that waited only for what its servers now give is ready; one that waits for more still waits)
    $Plan.Status = $Plan.Untargeted
    if ($Plan.Status -in 'Ready', 'NeedsInput') {
        $waiting = @($Plan.Steps | Where-Object { $_.Action -and $_.Status -ne 'Ready' }).Count -gt 0 -or @($Plan.UntargetedQuestions).Count -gt 0
        $Plan.Status = $(if ($waiting) { 'NeedsInput' } else { 'Ready' })
    }
}
