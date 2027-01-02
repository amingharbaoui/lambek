function Resolve-LambekTurn {
    param(
        [pscustomobject] $Plan,
        [string] $Text,
        [int] $Step
    )

    # "in python", "show me this in bash": the plan as a program in that language (it is shown, never run)
    $export = Resolve-LambekCodeRequest -Text $Text -Plan $Plan
    if ($export) { return $export }

    # "WIN01" to "which server?": the request read again with that server where the unclear one was said
    if ($Plan.PSObject.Properties['TargetSaid'] -and $Plan.TargetSaid -and @($Plan.Targets).Count -eq 0 -and "$($Plan.Original)".Contains($Plan.TargetSaid) -and
        (Test-Path -LiteralPath $script:Inventory.Path -PathType Leaf)) {
        $named = Find-LambekServerTarget -Text $Text -Servers @(Read-LambekInventory -Path $script:Inventory.Path)
        if ($named -and @($named.Servers).Count -gt 0 -and $named.Rest -notmatch '[\p{L}\p{N}]') {
            $there = New-LambekPlan -Text $Plan.Original.Replace($Plan.TargetSaid, $Text.Trim().TrimEnd('.', '!'))
            if (@($there.Steps | Where-Object { $_.Action }).Count -gt 0) { return [pscustomobject]@{ Kind = 'new'; Plan = $there; Answer = (ConvertTo-LambekAnswer -Plan $there) } }
        }
    }

    # "copialos a D:\Archive": the pronoun set apart from its verb
    $planLanguage = "$(@($Plan.Steps | Where-Object Language | Select-Object -First 1 | ForEach-Object { $_.Language }))"
    $apart = Split-LambekJoinedPronoun -Text $Text -Language @((ConvertTo-LambekRequest -Text $Text).Language, $planLanguage)
    $Text = $apart.Text

    # "12 x 13", "racine carree de 144": a calculation is answered, never read as a value of the plan
    $sum = Resolve-LambekCalculation -Text $Text
    if ($sum) { return [pscustomobject]@{ Kind = 'explain'; Plan = $Plan; Answer = $sum.Answer } }

    # A complete new command is always a new plan
    $fresh = New-LambekPlan -Text $Text
    $isNewCommand = $fresh.Status -eq 'Ready' -or @($fresh.Steps | Where-Object { $_.Action -and $_.Types -match '(^|\s)s(\s|$)' -and $_.Status -eq 'Ready' }).Count -gt 0
    if ($isNewCommand) {
        # ("restaure-les" after a deletion on a server: what it takes back is there, not on this machine)
        if (@(Get-LambekPlanTarget -Plan $Plan).Count -gt 0 -and (Test-LambekPointsBack -Text $Text)) { $fresh = Copy-LambekPlanTarget -From $Plan -To $fresh }
        return [pscustomobject]@{ Kind = 'new'; Plan = $fresh; Answer = (ConvertTo-LambekAnswer -Plan $fresh) }
    }

    # Something told, or a question about what was told: it is answered, and the plan in progress stays as it is
    # (while the plan waits for a detail, a sentence read with the dictionary alone may be that detail: it is tried as one first)
    $waits = $Plan.Status -ne 'Ready' -and @($Plan.Steps | Where-Object { $_.Action }).Count -gt 0
    $loose = @($fresh.Steps | Where-Object { $_.PSObject.Properties['Statement'] -and $_.Statement -and "$($_.Statement.Action)".StartsWith('verb:') }).Count -gt 0
    if (-not ($waits -and $loose) -and @($fresh.Steps | Where-Object { ($_.PSObject.Properties['Statement'] -and $_.Statement) -or ($_.PSObject.Properties['Asked'] -and $_.Asked) }).Count -gt 0) {
        return [pscustomobject]@{ Kind = 'explain'; Plan = $Plan; Answer = (ConvertTo-LambekAnswer -Plan $fresh) }
    }

    # "oui" to "did you mean ...?": the request suggested becomes the plan
    if ($Plan.PSObject.Properties['Suggestion'] -and $Plan.Suggestion) {
        # "yes" in any language: the question may have been asked in another one than the reply
        $yes = @(Get-LambekAvailableLanguage | ForEach-Object { $lexicon = Get-LambekLexicon -Language $_; $lexicon.FollowUp.Run; $lexicon.FollowUp.Filler })
        $words = @((ConvertTo-LambekNormalizedText -Text $Text) -split '[^\p{L}\p{N}]+' | Where-Object { $_ })
        if ($words.Count -gt 0 -and @($words | Where-Object { $_ -notin $yes }).Count -eq 0) {
            # A word the dictionary proposed is learned once the user said yes (a phrase is only used this time)
            $learned = ''
            if ($Plan.PSObject.Properties['Proposal'] -and $Plan.Proposal -and $Plan.Proposal.Word -notmatch '\s') {
                $proposal = $Plan.Proposal
                $language = @($Plan.Steps)[0].Language
                try {
                    Add-LambekWord -Word $proposal.Word -Meaning $proposal.To -Language $language | Out-Null
                    $learned = ((Get-LambekLexicon -Language $language).Answer.Learned -f $proposal.From, $proposal.To) + "`n"
                }
                catch { Write-Verbose "'$($proposal.Word)' could not be learned: $($_.Exception.Message)" }
            }
            $suggested = New-LambekPlan -Text $Plan.Suggestion
            return [pscustomobject]@{ Kind = 'new'; Plan = $suggested; Answer = "$learned$(ConvertTo-LambekAnswer -Plan $suggested)" }
        }
    }

    # A reply to "what does X mean?": the word it names is learned when its type is a solution of the equation,
    # then the request is read again with it
    $guessed = @($Plan.Steps | Where-Object { $_.PSObject.Properties['Guess'] -and $_.Guess -and $_.Status -ne 'Ready' })
    if ($guessed.Count -gt 0) {
        $guess = $guessed[0].Guess
        $reply = ConvertTo-LambekRequest -Text $Text -Language $guess.Language
        $grammarWords = (Get-LambekGrammarLexicon -Language $guess.Language).Words
        $meaning = @($reply.Words | Where-Object {
                $_ -ne $guess.Word -and $grammarWords.ContainsKey($_) -and @($grammarWords[$_] | Where-Object { $_ -in $guess.Types }).Count -gt 0
            }) | Select-Object -First 1
        # (a value, "dans le dossier Amin" to "what does Amin mean here?": it takes the place of the word this time, and no
        # word is learned to mean "a path", whichever one)
        if ("$meaning" -match '^_(?<type>[a-z]+)_$') {
            $type = $Matches['type']
            $value = @($reply.Entities | Where-Object Type -EQ $type | Select-Object -First 1)
            $meaning = $null
            $place = "$($Plan.Original)".IndexOf((Get-LambekSaidWord -Text $Plan.Original -Word $guess.Token))
            if ($value.Count -gt 0 -and $place -ge 0) {
                $length = (Get-LambekSaidWord -Text $Plan.Original -Word $guess.Token).Length
                $again = New-LambekPlan -Text $Plan.Original.Remove($place, $length).Insert($place, "$(if ($type -eq 'path') { '"' })$($value[0].Value)$(if ($type -eq 'path') { '"' })")
                if (@($again.Steps | Where-Object { $_.Action }).Count -gt 0) { return [pscustomobject]@{ Kind = 'edit'; Plan = $again; Answer = (ConvertTo-LambekAnswer -Plan $again) } }
            }
        }
        if ($meaning) {
            foreach ($word in @($guess.Token, $guess.Word | Select-Object -Unique)) {
                Add-LambekWord -Word $word -Meaning $meaning -Language $guess.Language | Out-Null
            }
            $again = New-LambekPlan -Text $Plan.Original
            $said = $meaning
            if (@($reply.Tokens).Count -eq 1) { $said = $Text.Trim().Trim([char[]] '"''.!:; ') }
            $learned = (Get-LambekLexicon -Language $guess.Language).Answer.Learned -f $guess.Token, $said
            return [pscustomobject]@{ Kind = 'edit'; Plan = $again; Answer = "$learned`n$(ConvertTo-LambekAnswer -Plan $again)"; Learned = $guess.Token }
        }
    }

    # "restart it", "renomme-le en Archive": the one thing the plan was about, in the place of the pronoun
    foreach ($spoken in @($apart.Language, (ConvertTo-LambekRequest -Text $Text).Language, $planLanguage | Where-Object { $_ } | Select-Object -Unique)) {
        $put = Resolve-LambekPronoun -Plan $Plan -Text $Text -Language $spoken -Joined $apart.Pronoun
        if ($put) {
            $put = Copy-LambekPlanTarget -From $Plan -To $put
            return [pscustomobject]@{ Kind = 'new'; Plan = $put; Answer = (ConvertTo-LambekAnswer -Plan $put) }
        }
    }

    # "delete them", "supprime-les": a new action on the files the plan was about (the referent of the pronoun)
    $said = ConvertTo-LambekRequest -Text $Text
    $pronouns = @((Get-LambekLexicon -Language $said.Language).FollowUp['Pronouns'])
    $referent = Select-LambekReferent -Plan $Plan -Tokens @($said.Tokens) -Language $said.Language
    $newStep = @($fresh.Steps | Where-Object Action | Select-Object -First 1)
    if ($referent -and $newStep.Count -eq 1 -and $fresh.Steps.Count -eq 1 -and $newStep[0].Status -ne 'Ready' -and @($said.Tokens | Where-Object { $_ -in $pronouns }).Count -gt 0) {
        $made = New-LambekPlan -Text $Text -Referent $referent.Parameters
        # ("verwijder ze": with a pronoun alone the verb may be the one of two actions; said with the things of the
        # plan, "verwijder de bestanden", it is one)
        if ($made.Status -ne 'Ready') {
            $clear = Resolve-LambekPronounNoun -Plan $Plan -Text $Text -Language $said.Language -Referent $referent.Parameters
            if ($clear) { $made = $clear }
        }
        $edited = Copy-LambekPlanTarget -From $Plan -To $made
        return [pscustomobject]@{ Kind = 'new'; Plan = $edited; Answer = (ConvertTo-LambekAnswer -Plan $edited) }
    }

    # A reply to "which file exactly?": a name, an order ("the newest"), a count, or all of them ("toutes")
    if ($Plan.Steps.Count -eq 1 -and $Plan.Steps[0].Action -and $Plan.Steps[0].Status -eq 'NeedsInput') {
        $only = $Plan.Steps[0]
        $action = (Get-LambekAction -Id $only.Action).Action
        if ($action.ContainsKey('Which') -and @($only.Questions | Where-Object { $_ -in @($action.Which.Question.Values) }).Count -gt 0) {
            $reply = ConvertTo-LambekRequest -Text $Text
            $every = @($reply.Tokens | Where-Object { $_ -in @($action.Which.All) }).Count -gt 0
            # (a message with the verb of another action is an order of its own, no reply: "affiche tous les fichiers" to
            # "which file?" of a deletion is never "all of them")
            $verbs = @($reply.Words | Where-Object { (Get-LambekActionIndex -Language $reply.Language).Known.Contains($_) -and (Test-LambekActionVerb -Word $_) })
            $another = $verbs.Count -gt 0 -and @($verbs | Where-Object { $_ -in $action.Verbs }).Count -eq 0
            $filled = Get-LambekParameter -Action $action -Request $reply -Grammar (Resolve-LambekGrammar -Request $reply)
            $picked = @($action.Which.By | Where-Object { $filled.Values.Contains($_) })
            # (and "all of them" says nothing of a step that has no value yet: the folder is asked first)
            if (-not $another -and ($picked.Count -gt 0 -or ($every -and @($only.Parameters.Keys).Count -gt 0))) {
                $values = [ordered]@{}
                foreach ($name in $picked) { $values[$name] = Format-LambekValue -Value $filled.Values[$name] }
                # The request named one file: "the newest" of "my image" is one image
                foreach ($parameter in $action.Parameters) {
                    if (-not $every -and $parameter.ContainsKey('Singular') -and $parameter.RequiredWith -in $picked -and -not $values.Contains($parameter.Name)) {
                        $values[$parameter.Name] = [string] $parameter.Singular
                    }
                }
                # All of them: the step as it is, now without the question
                if ($values.Count -eq 0) {
                    $first = @($only.Parameters.Keys)[0]
                    $values[$first] = Format-LambekValue -Value $only.Parameters[$first]
                }
                # (the question is answered, whichever value answered it)
                $edited = Clear-LambekWhichQuestion -Plan $Plan -Step 1
                foreach ($name in $values.Keys) { $edited = Set-LambekPlanParameter -Plan $edited -Step 1 -Name $name -Value $values[$name] }
                $answer = (Get-LambekLexicon -Language $only.Language).Answer
                return [pscustomobject]@{ Kind = 'edit'; Plan = $edited; Answer = ($answer.Edited -f (ConvertTo-LambekAnswer -Plan $edited)) }
            }
        }
    }

    # "cree un fichier automation.md" after a folder was made: an order that opens with its verb and names its own thing is
    # a new one, even when it still needs a detail; the plan done before it is never changed by it
    $named = @($fresh.Steps | Where-Object { $_.Action -and $_.Parameters.Contains('Name') })
    if ($Plan.Status -eq 'Ready' -and $fresh.Steps.Count -eq 1 -and $named.Count -eq 1 -and @($said.Words).Count -gt 1 -and (Test-LambekActionVerb -Word "$(@($said.Words)[0])")) {
        return [pscustomobject]@{ Kind = 'new'; Plan = $fresh; Answer = (ConvertTo-LambekAnswer -Plan $fresh) }
    }

    # Follow-ups use the language of the plan
    $language = 'auto'
    $first = @($Plan.Steps | Where-Object Language | Select-Object -First 1)
    if ($first.Count -gt 0) { $language = $first[0].Language }
    $request = ConvertTo-LambekRequest -Text $Text -Language $language
    $lexicon = Get-LambekLexicon -Language $request.Language
    $words = @($request.Words)
    $followUp = $lexicon.FollowUp
    $answer = $lexicon.Answer

    # Step number: "step 2", "etape 2"
    $target = $null
    if ($Step -gt 0 -and $Step -le $Plan.Steps.Count) { $target = $Step }
    $numbers = @($request.Entities | Where-Object Type -EQ 'number' | ForEach-Object { [int] $_.Value })
    if (@($words | Where-Object { $_ -in $followUp.Step }).Count -gt 0 -and $numbers.Count -gt 0) {
        $target = $numbers[0]
    }

    # "How many are there?": the plan is simulated, nothing changes, and the count is the answer
    $normalizedText = " $((ConvertTo-LambekNormalizedText -Text $Text) -replace '[^\p{L}\p{N}]+', ' ') "
    $asksCount = @($lexicon.HowMany | Where-Object { $_ -and $normalizedText.Contains(" $_ ") }).Count -gt 0
    $ownVerbs = @($request.Words | Where-Object { (Get-LambekActionIndex -Language $request.Language).Known.Contains($_) -and (Test-LambekActionVerb -Word $_) })
    # (said in another language than the plan, a verb is still one: "affiche tous les fichiers" after "delete a file")
    if ($said.Language -ne $request.Language) {
        $ownVerbs += @($said.Words | Where-Object { (Get-LambekActionIndex -Language $said.Language).Known.Contains($_) -and (Test-LambekActionVerb -Word $_) })
    }
    # (how many of what the plan is about: "combien y en a-t-il ?", "combien de fichiers ?", never of something else,
    # "combien de place il reste ?")
    if ($asksCount) {
        $about = @(ConvertTo-LambekBaseForm -Tokens @((ConvertTo-LambekNormalizedText -Text "$($Plan.Original)") -split '[^\p{L}\p{N}]+' | Where-Object { $_ }) -Language $request.Language)
        $asking = @($lexicon.HowMany | ForEach-Object { "$_" -split ' ' })
        $foreign = @($words | Where-Object {
                $_ -match '^\p{L}+$' -and -not $lexicon.StopWords.Contains($_) -and $_ -notin $asking -and $_ -notin $followUp.Filler -and $_ -notin $about -and -not (Test-LambekPackThing -Word $_ -Language $request.Language)
            })
        if ($foreign.Count -gt 0) { $asksCount = $false }
    }
    if ($asksCount -and $ownVerbs.Count -eq 0 -and $Plan.Status -eq 'Ready') {
        $simulation = Invoke-LambekPlan -Plan $Plan -Simulate
        # (a folder Lambek may not work in yet is not counted: it says so)
        if ($simulation.Status -eq 'NeedsAccess') {
            $said = Format-LambekPlural -Template $answer.NoAccess -Language $request.Language -Values @(@($simulation.Access).Count, (@($simulation.Access) -join ', '))
            return [pscustomobject]@{ Kind = 'explain'; Plan = $Plan; Answer = $said }
        }
        $counted = @($simulation.Steps | Where-Object { $null -ne $_.Count } | Select-Object -Last 1)
        if ($counted.Count -gt 0) {
            return [pscustomobject]@{ Kind = 'explain'; Plan = $Plan; Answer = ($answer.Count -f $counted[0].Count) }
        }
    }

    # Only small words and command words: run or explain
    $meaningful = @($words | Where-Object {
            -not $lexicon.StopWords.Contains($_) -and $_ -notin $followUp.Filler -and $_ -notin $followUp.Step -and $_ -ne '_number_'
        })
    $runWords = @($meaningful | Where-Object { $_ -in $followUp.Run })
    $explainWords = @($meaningful | Where-Object { $_ -in $followUp.Explain })

    if ($runWords.Count -gt 0 -and $runWords.Count -eq $meaningful.Count -and $Plan.Status -eq 'Ready') {
        return [pscustomobject]@{ Kind = 'run'; Plan = $Plan; Answer = $null }
    }
    if ($explainWords.Count -gt 0) {
        # "show me all files listed in WIN01" has "show" as "show me the details" has, but it is a request of its own:
        # beside the words of an explanation it names a thing an action works on ("files"), and it is no question. It is
        # read as a new request (even one that still needs a detail), not as a question about the plan before it
        # (21/12). A question stays one ("why did you delete that file?"): it asks about the plan
        $known = (Get-LambekActionIndex -Language $request.Language).Known
        $own = @($meaningful | Where-Object { $_ -notin $followUp.Explain } | Where-Object {
                $known.Contains($_) -or $(if ($lemma = Get-LambekKnownLemma -Token $_ -Language $request.Language -Lexicon $lexicon) { $known.Contains($lemma) } else { $false })
            })
        $question = $Text.TrimEnd().EndsWith('?') -or @($words | Where-Object { $_ -in @($lexicon.Interrogatives) }).Count -gt 0
        if ($own.Count -gt 0 -and -not $question -and @($fresh.Steps | Where-Object { $_.Action }).Count -gt 0) {
            return [pscustomobject]@{ Kind = 'new'; Plan = $fresh; Answer = (ConvertTo-LambekAnswer -Plan $fresh) }
        }
        $text = Get-LambekExplanation -Plan $Plan -Step $target -Language $request.Language
        return [pscustomobject]@{ Kind = 'explain'; Plan = $Plan; Answer = $text }
    }

    # A small word of the language the message is written in is no value, however the language of the plan reads it:
    # "starte ihn neu" names no service "ihn"
    $saidLexicon = Get-LambekLexicon -Language $said.Language
    # (in any language: the reply may be in another one than the plan)
    $assent = @(foreach ($one in Get-LambekAvailableLanguage | ForEach-Object { Get-LambekLexicon -Language $_ }) {
            $one.FollowUp.Run; $one.FollowUp.Explain; $one.FollowUp.Filler; $one.FollowUp['Pronouns']; $one.Negations
            if ($one.Dialogue -and $one.Dialogue['Categories']) { @($one.Dialogue.Categories['NoWords']) -split ' ' }
        })
    $assent += @($Plan.Steps | Where-Object { $_.Action } | ForEach-Object { $its = (Get-LambekAction -Id $_.Action).Action; if ($its.ContainsKey('Which')) { $its.Which.All } })
    $isSmall = {
        param($Value)
        $plain = ConvertTo-LambekNormalizedText -Text "$Value"
        # ("oui", "non", "tout": a yes, a no or an "all" said alone is no folder and no name; "T:\" is one)
        $parts = @($plain -split '[^\p{L}\p{N}]+' | Where-Object { $_ })
        if ($parts.Count -gt 0 -and $plain -notmatch '[\\/:.]' -and @($parts | Where-Object { $_ -notin $assent }).Count -eq 0) { return $true }
        @($said.Tokens).Count -gt 1 -and ($plain -in @($saidLexicon.FollowUp['Pronouns']) -or $saidLexicon.StopWords.Contains($plain))
    }

    # A reply to the open question of a step: "exemple.txt", "a folder"
    $open = @($Plan.Steps | Where-Object { $_.Action -and $_.Status -eq 'NeedsInput' })
    # (a message that opens with the verb of another action is an order of its own, no reply: "starte ihn neu" to "which
    # service?")
    $opening = "$(@($said.Words) | Select-Object -First 1)"
    if (@($said.Words).Count -gt 1 -and (Test-LambekActionVerb -Word $opening)) {
        $open = @($open | Where-Object { $opening -in @((Get-LambekAction -Id $_.Action).Action.Verbs) })
    }
    if ($target) { $open = @($open | Where-Object Step -EQ $target) }
    if ($open.Count -gt 0) {
        $pending = $open[0]
        $action = (Get-LambekAction -Id $pending.Action).Action
        $name = Get-LambekOpenParameter -Action $action -Parameters $pending.Parameters -Language $request.Language
        # A value asked for a word of the request ("old": older than what?)
        if (-not $name -and $pending.PSObject.Properties['Pending']) {
            $name = @($pending.Pending | Where-Object { -not $pending.Parameters.Contains($_) }) | Select-Object -First 1
        }
        if ($name) {
            $definition = $action.Parameters | Where-Object Name -EQ $name | Select-Object -First 1
            $filled = Get-LambekParameter -Action $action -Request $request -Grammar (Resolve-LambekGrammar -Request $request)
            $value = $null
            $accepted = @()
            if ($definition.ContainsKey('Entities')) { $accepted = @($definition.Entities) }
            $only = @($request.Entities)
            if ($filled.Values.Contains($name)) {
                $value = Format-LambekValue -Value $filled.Values[$name]
            }
            elseif ($only.Count -eq 1 -and $only[0].Type -in $accepted) {
                # The reply is just the value: a path, a name, a size
                $value = Format-LambekValue -Value $only[0].Value
            }
            elseif (-not $definition.ContainsKey('Words') -and (Test-LambekPlainValue -Text $Text)) {
                $value = $Text.Trim().Trim([char[]] '"''.!:; ')
                # A folder name like Downloads or Bureau becomes the folder of the user
                if ('path' -in $accepted) { $value = Expand-LambekPath -Text $value }
            }
            if ($value -and -not (& $isSmall $value)) {
                try {
                    $edited = Set-LambekPlanParameter -Plan $Plan -Step $pending.Step -Name $name -Value $value
                    return [pscustomobject]@{ Kind = 'edit'; Plan = $edited; Answer = ($answer.Edited -f (ConvertTo-LambekAnswer -Plan $edited)) }
                }
                catch {
                    Write-Verbose "The reply does not fit $($name): $($_.Exception.Message)"
                }
            }
        }
    }

    # "les pdf" to "que faut-il laisser de cote ?"
    $spared = Resolve-LambekLeftOut -Plan $Plan -Text $Text
    if ($spared) { return [pscustomobject]@{ Kind = 'edit'; Plan = $spared; Answer = ($answer.Edited -f (ConvertTo-LambekAnswer -Plan $spared)) } }

    # Values for the nodes of the plan: same action, new parameters.
    # A message without a verb of its own is a fragment of the plan ("and the videos?"): its words count too
    $candidates = @($Plan.Steps | Where-Object { $_.Action })
    if ($target) { $candidates = @($candidates | Where-Object Step -EQ $target) }
    $isFragment = $ownVerbs.Count -eq 0
    $adds = @($words | Where-Object { $_ -in @($followUp['Also']) }).Count -gt 0
    if ($candidates.Count -gt 0) {
        $grammar = Resolve-LambekGrammar -Request $request

        foreach ($candidate in @($candidates | Sort-Object Step -Descending)) {
            $action = (Get-LambekAction -Id $candidate.Action).Action
            $filled = Get-LambekParameter -Action $action -Request $request -Grammar $grammar
            # (a message with the verb of another action is not about the values of this one)
            if ($ownVerbs.Count -gt 0 -and @($ownVerbs | Where-Object { $_ -in $action.Verbs }).Count -eq 0) { continue }
            $changes = @($filled.Values.Keys | Where-Object {
                    $old = $null
                    if ($candidate.Parameters.Contains($_)) { $old = Format-LambekValue -Value $candidate.Parameters[$_] }
                    $definition = $action.Parameters | Where-Object Name -EQ $_ | Select-Object -First 1
                    $old -ne (Format-LambekValue -Value $filled.Values[$_]) -and ($definition.ContainsKey('Entities') -or ($isFragment -and $definition.ContainsKey('Words')))
                })
            $changes = @($changes | Where-Object { -not (& $isSmall (Format-LambekValue -Value $filled.Values[$_])) })
            if ($changes.Count -eq 0) { continue }

            $edited = $Plan
            # ("tous sauf les pdf": which file is answered, all of them)
            if ($action.ContainsKey('Which') -and @($request.Tokens | Where-Object { $_ -in @($action.Which.All) }).Count -gt 0) {
                $edited = Clear-LambekWhichQuestion -Plan $Plan -Step $candidate.Step
            }
            foreach ($name in $changes) {
                $value = $filled.Values[$name]
                # "the videos too": added to what the plan already keeps, when the parameter holds several values
                $definition = $action.Parameters | Where-Object Name -EQ $name | Select-Object -First 1
                if ($adds -and $definition['Many'] -and $candidate.Parameters.Contains($name)) {
                    $value = @(@($candidate.Parameters[$name]) + @($value) | Select-Object -Unique)
                }
                $edited = Set-LambekPlanParameter -Plan $edited -Step $candidate.Step -Name $name -Value (Format-LambekValue -Value $value)
            }
            $text = $answer.Edited -f (ConvertTo-LambekAnswer -Plan $edited)
            return [pscustomobject]@{ Kind = 'edit'; Plan = $edited; Answer = $text }
        }
    }

    # "seulement ceux qui sont arretes": some of the things of the plan
    $some = Resolve-LambekPointing -Plan $Plan -Text $Text -Language $request.Language
    if ($some) {
        $some = Copy-LambekPlanTarget -From $Plan -To $some
        return [pscustomobject]@{ Kind = 'edit'; Plan = $some; Answer = ($answer.Edited -f (ConvertTo-LambekAnswer -Plan $some)) }
    }

    # Nothing new understood: answer in the language of the plan unless the text says otherwise
    $answerLanguage = ''
    if (-not (Test-LambekLanguageSignal -Text $Text)) { $answerLanguage = $language }
    return [pscustomobject]@{ Kind = 'new'; Plan = $fresh; Answer = (ConvertTo-LambekAnswer -Plan $fresh -AnswerLanguage $answerLanguage) }
}
