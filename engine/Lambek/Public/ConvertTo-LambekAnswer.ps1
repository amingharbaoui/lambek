function ConvertTo-LambekAnswer {
    <#
    .SYNOPSIS
        Writes a short plain-language answer for a plan, its simulation, or its execution.
    .EXAMPLE
        New-LambekPlan 'delete the .log files in C:\Temp' | ConvertTo-LambekAnswer
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [PSTypeName('Lambek.Plan')]
        [pscustomobject] $Plan,

        [PSTypeName('Lambek.Simulation')]
        [pscustomobject] $Simulation,

        [PSTypeName('Lambek.Execution')]
        [pscustomobject] $Execution,

        # Language of the answer; by default the language of the request
        [string] $AnswerLanguage = '',

        # Only what the user must know or do: no restating of the request, no counts, no risk notes
        [switch] $Brief,

        # Tu or vous: by default the one the user's own words use, else vous
        [ValidateSet('', 'vous', 'tu')]
        [string] $Register = ''
    )

    process {
        $language = 'en'
        if ($Plan.Steps.Count -gt 0) { $language = $Plan.Steps[0].Language }
        if ($AnswerLanguage) { $language = $AnswerLanguage }
        $answer = (Get-LambekLexicon -Language $language).Answer
        $lines = [System.Collections.Generic.List[string]]::new()
        # Lines said as they came (a server's reply), never changed by the rules of the language
        $raw = [System.Collections.Generic.HashSet[int]]::new()
        if (-not $Register) { $Register = Get-LambekRegister -Text "$($Plan.Original)" -Language $language }
        # (nothing said in this message: the one the user last said in the chat)
        if (-not $Register -and $script:ChatRegister -and $language -eq 'fr') { $Register = $script:ChatRegister }
        if (-not $Register) { $Register = 'vous' }
        # What the memory gave: "like on 12 March: ..." or that nothing was remembered
        if (-not $Simulation -and -not $Execution -and $Plan.PSObject.Properties['Remark'] -and $Plan.Remark) { $lines.Add($Plan.Remark) }

        # Nothing to do: answer small talk, or say what Lambek can help with (a word to explain is something to do)
        $understood = @($Plan.Steps | Where-Object { $_.Action -or ($_.PSObject.Properties['Guess'] -and $_.Guess) })
        if ($understood.Count -eq 0) {
            $categories = @(Get-LambekCategory -Language $language)
            $titles = @($categories | ForEach-Object { $_.Title.ToLowerInvariant() })
            $topics = $titles -join ', '
            if ($titles.Count -gt 1) { $topics = ($titles[0..($titles.Count - 2)] -join ', ') + " $($answer.And) " + $titles[-1] }
            $example = "$(@($categories | ForEach-Object { $_.Examples } | Select-Object -First 1))"

            $reply = $null
            # (a reply in words, as an answer from what was told, is said in the register of the user; a calculation is kept as it is)
            if ($Plan.PSObject.Properties['Reply'] -and $Plan.Reply) { $reply = $Plan.Reply; if (-not ($Plan.PSObject.Properties['Spoken'] -and $Plan.Spoken)) { [void] $raw.Add($lines.Count) } }
            if (-not $reply) { $reply = Get-LambekTalk -Text "$($Plan.Original)" -Language $language -Topics $topics -Example $example -Vary }
            # What the router of acts knows of what nothing was read in: a story asked, an order for elsewhere, how the user feels
            if (-not $reply -and $Plan.PSObject.Properties['RouteReply'] -and $Plan.RouteReply -and $answer[$Plan.RouteReply]) { $reply = $answer[$Plan.RouteReply] -f $topics }
            # What the user told or asked, without asking for anything: Lambek says how it read it
            if (-not $reply) {
                $told = @($Plan.Steps | Where-Object { $_.PSObject.Properties['Act'] -and $_.Act -and $_.Act -ne 'Order' }) | Select-Object -First 1
                $said = (Get-LambekLexicon -Language $language).Dialogue
                if ($told -and $said -and $said.Say[$told.Act]) { $reply = $said.Say[$told.Act] }
                # What Lambek has to say about this very sentence ("who is she?") comes first
                if ($told -and $told.PSObject.Properties['ActSay'] -and $told.ActSay) { $reply = $told.ActSay }
                # A sentence whose meaning was read is said back: who, what, when
                if ($told -and $told.PSObject.Properties['Statement'] -and $told.Statement -and $said) {
                    # Every thing told in the message, one sentence each
                    $facts = @($Plan.Steps | Where-Object { $_.PSObject.Properties['Statement'] -and $_.Statement } | ForEach-Object { $_.Statement })
                    # About files or code, it is said that nothing is done ("yesterday I deleted..." is no order);
                    # about anything else ("my sister lives in Lyon") there was nothing to do: it is simply noted
                    $shape = 'Told'
                    if (@($facts | Where-Object { -not "$($_.Action)".StartsWith('verb:') }).Count -eq 0 -and $said.Say['Noted']) { $shape = 'Noted' }
                    # In an incognito chat, or when the user turned the memory off, it is kept for the conversation only
                    if (-not (Test-LambekKept -What 'Told')) { $shape += 'Here' }
                    $told_ = (@($facts | ForEach-Object { Format-LambekFact -Fact $_ -Language $language -Register $Register })) -join ' '
                    # (a language that learned no sentence to answer with says what it read, and nothing more)
                    $reply = $(if ("$($said.Say[$shape])") { $said.Say[$shape] -f $told_ } else { $told_ })
                    # Told in the place of what was told: what it took back is said
                    $replaced = @($facts | Where-Object { $_.PSObject.Properties['Replacing'] -and $_.Replacing } | ForEach-Object { $_.Replacing })
                    if ($replaced.Count -gt 0) {
                        $header = (Get-LambekCategoryVocabulary -Language $language).Data['Replaced']
                        if ($header) { $reply += "`n$header" }
                        foreach ($old in $replaced) { $reply += "`n- $(Format-LambekFact -Fact $old -Language $language -Register $Register)" }
                    }
                    # Told the opposite before: both are kept, and it is said
                    $everything = @((Get-LambekTold).ToArray()) + @((Get-LambekToldJournal).ToArray())
                    foreach ($fact in $facts) {
                        foreach ($other in @(Get-LambekContrary -Fact $fact -Facts $everything)) {
                            $reply += "`n" + ($said.Say['Opposite'] -f (Format-LambekFact -Fact $other -Language $language -Register $Register))
                        }
                    }
                    # More named as his than he said he has: said too
                    $clash = Get-LambekCountClash -Told @($facts) -Language $language -Register $Register
                    if ($clash) { $reply += "`n$clash" }
                }
                # A question about what was told is answered from the conversation, and only from it. A "pourquoi ?"
                # needs no sentence of its own: what the answer rested on is listed as it was told
                # (nor does a number counted from what was told: "3 Katzen.", with each sentence it rests on)
                $why = $told -and $told.PSObject.Properties['Asked'] -and $told.Asked -and $told.Asked.PSObject.Properties['Kind'] -and $told.Asked.Kind -in 'why', 'count'
                if ($told -and $told.PSObject.Properties['Asked'] -and $told.Asked -and $said -and ($said.Say['Recalled'] -or $why)) {
                    $reply = Get-LambekToldAnswer -Asked $told.Asked -Language $language -Register $Register
                    $reply = Confirm-LambekProof -Reply $reply -Language $language
                }
            }
            if (-not $reply -and $Plan.PSObject.Properties['Suggestion'] -and $Plan.Suggestion) { $reply = $answer.DidYouMean -f $Plan.Suggestion }
            if (-not $reply) { $reply = $answer.Unknown -f $topics }
            $lines.Add($reply)
            return Complete-LambekAnswer -Lines $lines -Raw $raw -Language $language -Register $Register
        }

        # Missing details or blocked plan
        if ($Plan.Status -ne 'Ready') {
            $questions = @($Plan.Questions | ForEach-Object { $_ -replace '^Steps? [\d, ]+: ', '' } | Select-Object -Unique)
            if ($Plan.Status -eq 'Invalid') {
                $lines.Add($answer.Stopped)
                foreach ($question in $questions) { $lines.Add($question) }
            }
            # (a doubt is no detail missing: the question says what stops Lambek, and is asked as it is)
            elseif ($questions.Count -eq 1 -and @($Plan.Steps | Where-Object { $_.PSObject.Properties['Doubt'] -and $_.Doubt }).Count -gt 0) {
                $lines.Add($questions[0])
            }
            elseif ($questions.Count -eq 1) {
                $lines.Add(($answer.NeedOne -f $questions[0]))
            }
            else {
                $lines.Add($answer.NeedMany)
                foreach ($question in $questions) { $lines.Add("- $question") }
            }
            return Complete-LambekAnswer -Lines $lines -Raw $raw -Language $language -Register $Register
        }

        # One sentence per step
        $sentences = foreach ($number in $Plan.Order) {
            $step = $Plan.Steps[$number - 1]
            $sentence = Get-LambekStepSentence -Step $step -Language $language -Units $answer.Units

            if ($Simulation -and $step.Output -notin 'code', 'mcp' -and $Plan.Steps.Count -gt 1) {
                $result = $Simulation.Steps | Where-Object Step -EQ $number
                if ($result) { $sentence += " ($($result.Count))" }
            }
            $sentence
        }

        if ($Brief) {
            # The request is not said back
        }
        elseif (@($sentences).Count -eq 1) {
            $lines.Add(($answer.Single -f @($sentences)[0]))
            # A value taken from the user's habits is said, so it can be changed
            $step = @($Plan.Steps)[0]
            if ($step.PSObject.Properties['FromHabit']) {
                foreach ($name in $step.FromHabit) { $lines.Add(($answer.Habit -f (Format-LambekHumanValue -Name $name -Value $step.Parameters[$name] -Units $answer.Units))) }
            }
            # How the action goes about it, when the pack says ("the largest files go first")
            $only = (Get-LambekAction -Id @($Plan.Steps)[0].Action).Action
            foreach ($note in Get-LambekActionNote -Action $only -Parameters @($Plan.Steps)[0].Parameters -Language $language) { $lines.Add($note) }
        }
        else {
            # A compound task says what it breaks down into
            if ($Plan.PSObject.Properties['Method'] -and $Plan.Method) { $lines.Add(($answer.Method -f $Plan.Method.Word, @($sentences).Count)) }
            else { $lines.Add(($answer.Steps -f @($sentences).Count)) }
            $index = 1
            foreach ($sentence in $sentences) {
                $lines.Add("$index. $($sentence.Substring(0, 1).ToUpperInvariant())$($sentence.Substring(1)).")
                $index++
            }
            foreach ($edge in @($Plan.Edges | Select-Object -First 1)) {
                $lines.Add(($answer.Waits -f $edge.To, $edge.From, $edge.Reason))
            }
        }

        # A word read from what it looks like is said, so a wrong reading can be seen before anything runs
        foreach ($step in $Plan.Steps) {
            if (-not $step.PSObject.Properties['Senses']) { continue }
            foreach ($sense in $step.Senses) {
                if ($sense.Sense -ne 'dictionary') { $lines.Add(($answer.Understood -f $sense.From, $sense.To)); continue }
                # A word of the dictionary: how it leads to the known word (synonym, a way to, narrower, close)
                $relation = 'near'
                if ($sense.Relation -in 'form', 'synonym', 'hyper', 'hypo') { $relation = $sense.Relation }
                $lines.Add(($answer.Dictionary[$relation] -f $sense.From, $sense.To))
            }
        }

        # A vague word read with a threshold says the threshold ("gros": more than 50 MB)
        foreach ($step in $Plan.Steps) {
            if ($step.PSObject.Properties['Vague'] -and $step.Vague -and -not $step.Vague.Core) { $lines.Add(($answer.VagueNote -f $step.Vague.Word, $step.Vague.Shown)) }
        }

        $onlyCode = @($Plan.Steps | Where-Object { $_.Output -ne 'code' }).Count -eq 0
        $mcpSteps = @($Plan.Steps | Where-Object { $_.Output -eq 'mcp' })
        $commandSteps = @($Plan.Steps | Where-Object { $_.Output -eq 'command' })

        # The servers left out, said by name and why: "LNX01: nothing will be done there (it does not answer)." (In
        # the app, for two servers or more, the row of each server says it already: in its brief words nothing is said
        # twice)
        $leftOut = {
            param($Servers, $Template, $Skip)
            if ($Brief -and @(Get-LambekPlanTarget -Plan $Plan).Count -ge 2) { return }
            foreach ($server in @($Servers | Where-Object { $null -ne $_ -and $_.Status -notin $Skip })) {
                $why = switch ($server.Status) {
                    'Unreachable' { $answer.NoAnswer }
                    # (skipped after one failure, or once too many had failed)
                    'Skipped' {
                        if ($server.PSObject.Properties['Limit'] -and $server.Limit -gt 0) { $answer.TooManyFailed -f $server.Failed, $server.Of }
                        else { $answer.AfterFailure }
                    }
                    'Dropped' { $answer.Dropped }
                    default { if ($server.Reason) { $server.Reason } else { $server.Status } }
                }
                $lines.Add(($Template -f $server.Name, $why))
            }
        }

        # What happens next
        if ($Execution) {
            if ($Execution.Status -eq 'Completed') {
                # What each step did, in numbers: "I deleted 3 files (1.2 GB)."; in a brief answer, what a reading step
                # found: its rows come under it
                $readings = [System.Collections.Generic.List[string]]::new()
                $reports = @(foreach ($result in $Execution.Steps) {
                        $done = $Plan.Steps[$result.Step - 1]
                        if ($Brief -and $done.Output -notin 'code', 'mcp' -and -not @($done.Writes).Count -and $done.Risk -eq 'low') {
                            $found = Get-LambekReadingAnswer -Step $done -Result $result -Language $language
                            if ($found) { $readings.Add($found) }
                            continue
                        }
                        if (-not $result.PSObject.Properties['Summary'] -or -not $result.Summary) { continue }
                        Get-LambekReport -Step $done -Summary $result.Summary -Language $language -Short:$Brief
                    })
                if ($onlyCode) { $lines.Add($answer.DoneCode) }
                elseif ($reports.Count -gt 0) {
                    if ($Brief) { $lines.Add($answer.DoneBrief) }
                    foreach ($report in $reports) { $lines.Add($report) }
                }
                elseif ($Brief) {
                    # A change is only said to be done; a reading that found nothing says so, or the answer would be empty
                    $rows = 0
                    foreach ($result in $Execution.Steps) { if ($result.PSObject.Properties['Output'] -and $null -ne $result.Output) { $rows += @($result.Output).Count } }
                    if (@($commandSteps | Where-Object { @($_.Writes).Count -gt 0 -or $_.Risk -ne 'low' }).Count -gt 0) { $lines.Add($answer.DoneBrief) }
                    elseif ($commandSteps.Count -gt 0 -and $rows -eq 0) { $lines.Add($answer.FoundNothing) }
                }
                elseif ($commandSteps.Count -gt 0 -or $mcpSteps.Count -eq 0) {
                    $mcpNumbers = @($mcpSteps | ForEach-Object { $_.Step })
                    $count = ($Execution.Steps | Where-Object { $_.Step -notin $mcpNumbers } | Measure-Object -Property Count -Sum).Sum
                    $lines.Add((Format-LambekPlural -Template $answer.Done -Language $language -Values @([int] $count)))
                }
                foreach ($found in $readings) { $lines.Add($found) }
                # Words that say which ones and that Lambek cannot use ("modified today"): said with what was found
                $ignored = @($Plan.Steps | ForEach-Object { if ($_.PSObject.Properties['Ignored']) { $_.Ignored } } | Where-Object { $_ } | Select-Object -Unique)
                if ($ignored.Count -gt 0) { $lines.Add(((Get-LambekLexicon -Language $language).UnusedQuestion -f ($ignored -join ', '))) }
                # The check after the run: only said when something did not change as planned
                $unverified = @($Execution.Steps | ForEach-Object { if ($_.PSObject.Properties['Unverified']) { $_.Unverified } })
                if ($unverified.Count -gt 0) { $lines.Add((Format-LambekPlural -Template $answer.Unverified -Language $language -Values @($unverified.Count))) }
                # Folders the listing could not open: said, never passed over in silence
                $unread = @($Execution.Steps | ForEach-Object { if ($_.PSObject.Properties['Unread']) { $_.Unread } } | Where-Object { $_ })
                if ($unread.Count -gt 0) {
                    $shown = (@($unread | Select-Object -First 3) -join ', ')
                    if ($unread.Count -gt 3) { $shown += ', ...' }
                    $lines.Add((Format-LambekPlural -Template $answer.Unread -Language $language -Values @($unread.Count, $shown)))
                }
                # Words understood from a rephrasing, learned while the plan ran
                if ($Execution.PSObject.Properties['Learned']) {
                    foreach ($word in $Execution.Learned) { $lines.Add(($answer.LearnedSeen -f $word.Word, $word.Meaning)) }
                }

                # What each MCP server replied
                foreach ($step in $mcpSteps) {
                    $result = $Execution.Steps | Where-Object Step -EQ $step.Step
                    $server = (Get-LambekAction -Id $step.Action).Action.Mcp.Server
                    $reply = (@($result.Output) -join "`n").Trim()
                    if (-not $reply) { $lines.Add(($answer.McpEmpty -f $server)); continue }
                    if ($reply.Length -gt 1200) { $reply = $reply.Substring(0, 1200) + '...' }
                    $lines.Add(($answer.McpReply -f $server))
                    [void] $raw.Add($lines.Count)
                    $lines.Add($reply)
                }
            }
            elseif ($Execution.Status -eq 'Refused') {
                $lines.Add(($answer.Refused -f $Execution.Reason))
            }
            elseif ($Execution.Status -eq 'NeedsAccess') {
                $lines.Add((Format-LambekPlural -Template $answer.NoAccess -Language $language -Values @(@($Execution.Access).Count, (@($Execution.Access) -join ', '))))
            }
            else {
                # Read on several servers, some of which did not answer: what the others gave is the answer, and the row of
                # each server says which one did not
                $found = @()
                $some = $Execution.PSObject.Properties['Servers'] -and @($Execution.Servers | Where-Object Status -EQ 'Completed').Count -gt 0
                if ($Brief -and $some -and @($Plan.Steps | Where-Object { @($_.Writes).Count -gt 0 -or $_.Risk -ne 'low' }).Count -eq 0) {
                    $found = @(foreach ($result in $Execution.Steps) { Get-LambekReadingAnswer -Step $Plan.Steps[$result.Step - 1] -Result $result -Language $language }) | Where-Object { $_ }
                }
                if (@($found).Count -gt 0) { foreach ($line in $found) { $lines.Add($line) } }
                else {
                    $failed = $Execution.Steps | Where-Object Status -EQ 'Failed' | Select-Object -First 1
                    $why = ConvertTo-LambekReason -Text $failed.Error -Language $language
                    # (the number of a step means nothing when there is only one, nor do steps after the last one)
                    if ($Brief -and @($Plan.Steps).Count -eq 1) { $lines.Add($why) }
                    else { $lines.Add(($answer.Failed -f $failed.Step, $why)) }
                    if ($failed.Step -ne @($Plan.Order)[-1]) { $lines.Add($answer.AfterFail) }
                }
            }
            # (on servers: those where nothing was done, left out before or skipped after a failure)
            if ($Execution.Status -ne 'Refused' -and $Execution.PSObject.Properties['Servers']) {
                & $leftOut @($Execution.Servers | Where-Object { $_.LeftOut -or $_.Status -eq 'Skipped' }) $answer.LeftOutDone @('Completed')
            }
        }
        elseif ($Simulation) {
            $count = 0
            $bytes = 0L
            # (a simulation that did not run, a folder Lambek may not work in yet, has no steps to count)
            if (@($Simulation.Steps).Count -gt 0) {
                $count = ($Simulation.Steps | Measure-Object -Property Count -Sum).Sum
                $bytes = [long] ($Simulation.Steps | Measure-Object -Property Bytes -Sum).Sum
            }

            # MCP calls are shown exactly as they will be sent
            foreach ($step in $mcpSteps) {
                $call = $step.Script | ConvertFrom-Json -AsHashtable
                $arguments = $answer.McpNoArguments
                if ($call.arguments.Count -gt 0) { $arguments = $call.arguments | ConvertTo-Json -Depth 10 -Compress }
                $lines.Add(($answer.McpCall -f $call.tool, $call.server, $arguments))
            }

            # Files that would be touched
            # (a step that makes or names one thing, a folder created or a file renamed, matches nothing: it is not
            # "nothing would change")
            $selecting = @($commandSteps | Where-Object { @((Get-LambekAction -Id $_.Action).Action.Template) -match 'Get-ChildItem' })
            # On servers, a simulation that cannot go on says why, and nothing about files: no server answered (each
            # one said), or a step no server can do
            $remote = $Simulation.PSObject.Properties['Servers'] -and @($Simulation.Servers).Count -gt 0
            # (a folder Lambek may not work in yet: it is asked for, nothing is said about files)
            if ($Simulation.Status -eq 'NeedsAccess') {
                $lines.Add((Format-LambekPlural -Template $answer.NoAccess -Language $language -Values @(@($Simulation.Access).Count, (@($Simulation.Access) -join ', '))))
            }
            elseif ($remote -and $Simulation.Status -eq 'Failed') {
                if (@($Simulation.Servers | Where-Object Status -EQ 'Ready').Count -eq 0) { & $leftOut $Simulation.Servers $answer.LeftOut @('Ready') }
                else { foreach ($failed in @($Simulation.Steps | Where-Object Status -EQ 'Failed')) { $lines.Add(($answer.Failed -f $failed.Step, (ConvertTo-LambekReason -Text $failed.Message -Language $language))) } }
            }
            # (here, a step that cannot be simulated says why, and nothing about what it would touch)
            elseif ($Simulation.Status -eq 'Failed' -and @($Simulation.Steps | Where-Object Status -EQ 'Failed').Count -gt 0) {
                foreach ($failed in @($Simulation.Steps | Where-Object Status -EQ 'Failed')) { $lines.Add(($answer.Failed -f $failed.Step, (ConvertTo-LambekReason -Text $failed.Message -Language $language))) }
            }
            elseif ($commandSteps.Count -gt 0 -or $mcpSteps.Count -eq 0) {
                if ($count -eq 0 -and ($selecting.Count -gt 0 -or $commandSteps.Count -eq 0)) {
                    # ("supprime le dossier essai", a folder with no file in it: what is there, and what is not done)
                    $only = @($Plan.Steps | Where-Object { $_.Action })
                    if ($only.Count -eq 1 -and $only[0].Parameters.Contains('Path') -and @($only[0].Parameters.Keys).Count -eq 1 -and $answer['NoFileThere'] -and
                        'gone' -in @((Get-LambekAction -Id $only[0].Action).Action['Effect'])) { $lines.Add(($answer.NoFileThere -f $only[0].Parameters['Path'])) }
                    else { $lines.Add($answer.Nothing) }
                }
                elseif ($count -eq 0) {
                    # (said by the plan itself: "create a folder named archive in /tmp/e2e")
                }
                elseif ($Brief) {
                    # The files are listed with the stages, not counted here
                }
                elseif ($bytes -gt 0) {
                    $size = Format-LambekHumanValue -Name 'Size' -Value $bytes -Units $answer.Units
                    $lines.Add((Format-LambekPlural -Template $answer.Matches -Language $language -Values @($count, $size)))
                }
                else {
                    $lines.Add((Format-LambekPlural -Template $answer.MatchesCount -Language $language -Values @($count)))
                }
            }
            # (on servers: those the plan will leave out, and why)
            if ($Simulation.PSObject.Properties['Servers'] -and $Simulation.Status -eq 'Ready') {
                & $leftOut $Simulation.Servers $answer.LeftOut @('Ready')
            }
            # Nothing to change: no confirmation to ask for; a plan that only reads, or only adds what is not there yet,
            # runs at once, so it asks for nothing
            $asks = $(if ($Simulation.PSObject.Properties['Asks']) { $Simulation.Asks } else { $Simulation.Risk -ne 'low' })
            # (the app asks under the answer itself, with what would be done and, for what cannot be undone, the code
            # to type: in its brief words nothing is said twice)
            if (-not $Brief) {
                if ($Simulation.ConfirmationCode -and ($count -gt 0 -or $mcpSteps.Count -gt 0)) { $lines.Add(($answer.Approval -f $Simulation.ConfirmationCode)) }
                elseif ($asks -and ($count -gt 0 -or $mcpSteps.Count -gt 0)) { $lines.Add($answer.ReadyToRun) }
            }
        }
        elseif ($Brief) {
            # A plan alone needs no words: its reading is in the status
        }
        elseif ($onlyCode) {
            $lines.Add($answer.CodeOnly)
        }
        elseif ($mcpSteps.Count -gt 0 -and $commandSteps.Count -eq 0) {
            $servers = @($mcpSteps | ForEach-Object { (Get-LambekAction -Id $_.Action).Action.Mcp.Server } | Select-Object -Unique) -join ', '
            $lines.Add(@{ low = $answer.McpLow; medium = $answer.McpMedium; high = $answer.McpHigh }[$Plan.Risk] -f $servers)
        }
        elseif ($Plan.Risk -eq 'low' -and @($commandSteps | Where-Object { $_.Writes.Count -gt 0 }).Count -gt 0) {
            $lines.Add($answer.RiskCreate)
        }
        else {
            # A change that can be undone is not said to be final ("delete" puts the files in Lambek's trash)
            $risk = @{ low = $answer.RiskLow; medium = $answer.RiskMedium; high = $answer.RiskHigh }[$Plan.Risk]
            $final = @($commandSteps | Where-Object { $_.Risk -eq 'high' -and -not (Test-LambekReversible -Step $_) })
            if ($Plan.Risk -eq 'high' -and $final.Count -eq 0) { $risk = $answer.RiskUndo }
            $lines.Add($risk)
        }

        # The servers it is for ("On WIN01 and LNX01."), without those the user left out
        $targets = @(Get-LambekPlanTarget -Plan $Plan | Where-Object { -not $Plan.PSObject.Properties['Dropped'] -or $_ -notin @($Plan.Dropped) })
        if (-not $Simulation -and -not $Execution -and $targets.Count -gt 0 -and $understood.Count -gt 0) {
            # (a server whose folder Lambek took itself says which: "On LNX01, in /srv/lambek-lab, the only folder...")
            $auto = $(if ($Plan.PSObject.Properties['AutoValues']) { $Plan.AutoValues } else { @{} })
            $plain = @($targets | Where-Object { -not $auto.Contains($_) })
            if ($plain.Count -gt 0) { $lines.Add(($answer.OnServers -f (Join-LambekServerName -Names $plain -And $answer.And))) }
            # (servers that share the same folder are said in one line, so dozens of servers do not make dozens of lines)
            $byFolder = [ordered]@{}
            foreach ($name in @($targets | Where-Object { $auto.Contains($_) })) {
                foreach ($folder in @($auto[$name].Values | Select-Object -Unique)) {
                    if (-not $byFolder.Contains($folder)) { $byFolder[$folder] = [System.Collections.Generic.List[string]]::new() }
                    $byFolder[$folder].Add($name)
                }
            }
            foreach ($folder in $byFolder.Keys) { $lines.Add(($answer.InOnlyFolder -f (Join-LambekServerName -Names @($byFolder[$folder]) -And $answer.And), $folder)) }
        }

        return Complete-LambekAnswer -Lines $lines -Raw $raw -Language $language -Register $Register
    }
}
