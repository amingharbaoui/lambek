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
        # (or the folder that completes what is said: "cree un dossier archives", named and with no place; "copie les
        # fichiers .log vers /srv/archives", with no place to take them from)
        $lacks = $null
        if ($named.Count -eq 1) { $lacks = $named[0] }
        elseif ($step.Status -eq 'NeedsInput' -and $action.ContainsKey('RequireOneOf') -and (Get-LambekMissingParameter -Action $action -Parameters $step.Parameters -Language $step.Language).Missing -contains 'RequireOneOf') {
            $lacks = @(foreach ($set in $action.RequireOneOf.Sets) {
                    $absent = @($set | Where-Object { -not $step.Parameters.Contains($_) })
                    if ($absent.Count -eq 1 -and $absent[0] -in $named -and @($action.Parameters | Where-Object { $_.Name -eq $absent[0] -and $_.ContainsKey('Question') }).Count -eq 1) { $absent[0] }
                }) | Select-Object -First 1
        }
        if ($lacks -and $lacks -in $named -and -not $step.Parameters.Contains($lacks)) {
            $name = $lacks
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
            $general = $(if ($action.ContainsKey('RequireOneOf')) { @($action.RequireOneOf.Question.Values) })
            $left = @($step.Questions | Where-Object { $_ -ne $asked -and $_ -notin $general })
            # (a word of the request the folder did not explain is asked, never run past: "the files of the planet")
            $root = @($servers | ForEach-Object { @($_.Roots) })[0]
            if ($left.Count -eq 0 -and $step.Status -eq 'NeedsInput' -and $root) { $left = @(Get-LambekFolderDoubt -Step $step -Name $name -Folder $root) }
            if ((Get-LambekMissingParameter -Action $action -Parameters $probe -Language $step.Language).Missing.Count -eq 0 -and $left.Count -eq 0 -and $step.Status -eq 'NeedsInput') {
                $step.Status = 'Ready'
                # (what the step is, read from the values of its first server: what it outputs, reads and writes)
                $first = @($servers | Where-Object { (Get-LambekServerParameter -Plan $Plan -Step $step -Server $_.Name).Contains($name) })[0]
                if ($first) {
                    $copy = $step.PSObject.Copy()
                    $copy.Parameters = Get-LambekServerParameter -Plan $Plan -Step $step -Server $first.Name
                    $copy = Complete-LambekStep -Step $copy -Trash (Get-LambekServerTrash -Server $first) -OnServer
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
