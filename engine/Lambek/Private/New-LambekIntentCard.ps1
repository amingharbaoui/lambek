function New-LambekIntentCard {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Builds an object in memory only.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Evidence,

        [Parameter(Mandatory)]
        [pscustomobject] $Scoring,

        [hashtable] $ParameterCache,

        # Weights learned from the plans the user ran: they may settle a close call, never make a change easier
        [pscustomobject] $Adapted,

        # The parameters of the step before, for a pronoun ("copy the images to D:\B then delete them")
        [System.Collections.IDictionary] $Referent
    )

    $request = $Evidence.Request
    $grammar = $Evidence.Grammar
    $implied = @()
    $doubt = $null
    $language = $request.Language
    $lexicon = Get-LambekLexicon -Language $language
    $selection = Select-LambekIntent -Evidence $Evidence -Scoring $Scoring
    if ($Adapted) {
        $learned = Select-LambekIntent -Evidence $Evidence -Scoring $Adapted
        $readOnly = $learned.Best -and $learned.Best.Action.Risk -eq 'low' -and (-not $selection.Best -or $selection.Best.Action.Risk -eq 'low')
        if ($readOnly) {
            $selection = $learned
        }
        elseif ($selection.Status -eq 'Found' -and ($learned.Status -ne 'Found' -or $learned.Best.Action.Id -ne $selection.Best.Action.Id)) {
            # The two readings disagree on an action that changes things: ask
            $other = @($learned.Ranked | Where-Object { $_.Action.Id -ne $selection.Best.Action.Id }) | Select-Object -First 1
            $rest = @($selection.Ranked | Where-Object { $_.Action.Id -ne $selection.Best.Action.Id -and (-not $other -or $_.Action.Id -ne $other.Action.Id) })
            $selection = [pscustomobject]@{ Status = 'Ambiguous'; Best = $selection.Best; Ranked = @($selection.Best) + @($other | Where-Object { $_ }) + $rest; Integrity = $selection.Integrity }
        }
    }
    $best = $selection.Best

    # A question word as the verb ("which files...", "quels fichiers...") asks to read files placed or sorted somehow:
    # with nothing to place or sort them ("what time is it", "quelle heure est-il"), it is not a request
    $asking = $grammar.PSObject.Properties['Head'] -and $grammar.Head -and $grammar.Head.Word -in $lexicon.Interrogatives
    if (-not $grammar.IsSentence -and @($request.Words | Where-Object { $_ -in $lexicon.Interrogatives }).Count -gt 0) {
        $verbs = @($grammar.Assignment | Where-Object { $_.Type -match '(^|\s)s(\s|$)' -and $_.Word -notin $lexicon.Interrogatives })
        $asking = $verbs.Count -eq 0
    }
    if ($asking) {
        $readers = @($Evidence.Candidates | ForEach-Object { $_.Action })
        if ($best) { $readers = @($best.Action) }
        $named = @($readers | ForEach-Object { $_.Parameters } | Where-Object { $_.ContainsKey('Words') } | ForEach-Object { $_.Words.Keys })
        $grounded = @($request.Entities).Count -gt 0 -or @($request.Words | Where-Object { $_ -in $named }).Count -gt 0
        if (-not $grammar.IsSentence -or -not $grounded) {
            $selection = [pscustomobject]@{ Status = 'Unknown'; Best = $null; Ranked = @(); Integrity = $null }
            $best = $null
            $Evidence = [pscustomobject]@{ Request = $request; Grammar = $grammar; Candidates = $Evidence.Candidates; Guess = $null }
        }
    }

    # Only an order may become an action: what the user tells, asks about the world, or says about something else
    # is recognised as such, and nothing is chosen for it
    $act = Get-LambekDialogueAct -Request $request -Grammar $grammar
    # A tool of a server takes words no pack knows as its arguments (the title of a note): that is still an order
    if ($act.Rule -eq 'nothing known' -and $best -and $best.Action['Output'] -eq 'mcp') { $act = [pscustomobject]@{ Kind = 'Order'; Rule = $null; Say = $null; Subject = $null } }
    $statement = $null
    $recall = $null

    # A sentence that is no order the packs know, and names nothing of theirs (no place, no file), may be about
    # anything at all: it is read with the words of the dictionary, as something told or something asked
    $general = $null
    # (a quantity is no thing of theirs: "3 days", "2 km" are told like "3 cats", "j'ai 3 jours")
    $quantities = @(Get-LambekQuantityType)
    $theirs = @($request.Entities | Where-Object { "$($_.Type)" -notin $quantities }).Count
    # ("does the school close?" is no order, even when "close" is the verb of one: a sentence that opens with the verb
    # that asks whether is read with the dictionary too, and stays an order unless it reads as that question)
    $polar = @(); if ($lexicon.Dialogue -and $lexicon.Dialogue['General']) { $polar = @($lexicon.Dialogue['General']['Polar']) }
    $opensAsking = @($request.Tokens).Count -gt 0 -and @($request.Tokens)[0] -in $polar
    if ($theirs -eq 0 -and $act.Rule -notin 'told', 'forget' -and ($act.Kind -ne 'Order' -or $selection.Status -eq 'Unknown' -or $opensAsking)) {
        $general = Get-LambekGeneralReading -Request $request
        if ($general -and $opensAsking -and $act.Kind -eq 'Order' -and $selection.Status -ne 'Unknown' -and -not ($general.Kind -eq 'question' -and $general.Asked -eq 'whether')) { $general = $null }
        # "she works at a bank" with nobody named before: a sentence told, about someone Lambek cannot tell
        if ($general -and $general.Kind -eq 'unresolved') {
            $act = [pscustomobject]@{ Kind = 'Report'; Rule = 'unresolved'; Say = ($lexicon.Dialogue.Say['WhoIs'] -f $general.Pronoun); Subject = $null }
            $general = $null
        }
        if ($general -and $act.Kind -eq 'Order') {
            $kind = 'Report'
            if ($general.Kind -eq 'question') { $kind = 'Question' }
            $act = [pscustomobject]@{ Kind = $kind; Rule = 'general'; Say = $lexicon.Dialogue.Say[$kind]; Subject = $null }
        }
    }
    # "mes photos sont dans D:\Photos", "my backups are in E:\Saves": where things are, told with a place the packs know and no
    # action of theirs, is a thing told too. Only what is, with the verb that says so: anything done with a place is an order
    elseif ($theirs -gt 0 -and $selection.Status -eq 'Unknown' -and $act.Rule -notin 'told', 'forget' -and $act.Kind -ne 'Question' -and "$($request.Original)".TrimEnd() -notmatch '\?$' -and
        @($request.Entities | Where-Object { "$($_.Type)" -ne 'path' -and "$($_.Type)" -notin $quantities }).Count -eq 0) {
        $placed = Get-LambekGeneralReading -Request $request
        if ($placed -and $placed.Kind -eq 'statement' -and $placed.Helper -and @($placed.Roles.Keys).Count -in 1, 2) {
            $general = $placed
            $act = [pscustomobject]@{ Kind = 'Report'; Rule = 'general'; Say = $lexicon.Dialogue.Say['Report']; Subject = $null }
        }
    }
    if ($act.Kind -ne 'Order') {
        # A question about what was told is answered from the conversation
        if ($act.Kind -eq 'Question') { $recall = Get-LambekAsked -Request $request -Grammar $grammar -Act $act -Candidates @($Evidence.Candidates) }
        # What is told keeps its meaning, read with the action its verb names: it is understood, never carried out
        if ($act.Kind -eq 'Report' -and $selection.Status -eq 'Found' -and $best) {
            $statement = Get-LambekStatement -Request $request -Grammar $grammar -Act $act -Action $best.Action
        }
        # Nothing read with the packs: the reading with the dictionary says what is told, or what is asked
        # (a question read by the router stays a question: "why is the sky blue" tells nothing)
        if ($general -and $general.Kind -eq 'statement' -and $act.Kind -eq 'Question') { $general = $null }
        # A question read with a verb of a pack stays so, unless that verb is only a correction of the word typed
        # ("live" corrected to "move"): then the word typed is the one meant
        # The same when the verb typed is no verb of the action the packs read ("travaille" is not "create")
        if ($recall -and $general -and @($request.Corrections).Count -eq 0) {
            $theirs = @($recall.Actions | ForEach-Object { (Get-LambekAction -Id $_).Action.Verbs } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
            if ((ConvertTo-LambekNormalizedText -Text "$($general.Verb)") -in $theirs) { $general = $null }
        }
        if (-not $statement -and $general) {
            $recall = $null
            if ($general.Kind -eq 'statement') {
                $statement = ConvertTo-LambekGeneralFact -Reading $general -Request $request
                # (told in the place of what was told, "non, ma soeur habite a Paris": kept without the words that take
                # it back, and what it takes back is found when it is kept, Add-LambekTold)
                $corrected = Get-LambekTakenBackText -Text "$($request.Original)" -Language $language
                if ($corrected) {
                    $statement.Text = $corrected
                    $statement | Add-Member -NotePropertyName Correcting -NotePropertyValue $true -Force
                }
            }
            else { $recall = ConvertTo-LambekGeneralAsked -Reading $general -Request $request }
            $act = [pscustomobject]@{ Kind = $(if ($statement) { 'Report' } else { 'Question' }); Rule = 'general'; Say = $act.Say; Subject = $null }
        }
        # A sentence that ends with a question mark asks; it never tells. "what is the capital of Spain?" and
        # "l'ecole est-elle fermee ?" are not kept as things told when no reading found what they ask. Nor one that
        # opens with a question word, typed without its mark: "what was the last movie he was in"
        $opens = $false
        if ($statement -and $lexicon.Dialogue -and $lexicon.Dialogue['QuestionStarts']) {
            $plainStart = " $(((ConvertTo-LambekNormalizedText -Text "$($request.Original)") -replace '[^\p{L}\p{N}]+', ' ').Trim()) "
            $opens = @($lexicon.Dialogue['QuestionStarts'] | Where-Object { $plainStart.StartsWith(" $_ ") }).Count -gt 0
        }
        # (nor one whose subject comes after its verb, tied to it: "y a-t-il des restaurants...", read by Test-LambekInversion)
        if ($statement -and ("$($request.Original)".TrimEnd() -match '\?$' -or $opens -or (Test-LambekInversion -Request $request))) {
            $statement = $null
            $act = [pscustomobject]@{ Kind = 'Question'; Rule = 'mark'; Say = $lexicon.Dialogue.Say['Question']; Subject = $null }
            # (what it tells is what it asks, asked of what was told: "Heidi est une chevre ?" is "est-ce que Heidi est
            # une chevre ?", answered yes, no, or that nobody told it)
            if ($general -and $general.Kind -eq 'statement' -and "$($request.Original)".TrimEnd() -match '\?$') { $recall = ConvertTo-LambekGeneralAsked -Reading $general -Request $request }
        }
        $selection = [pscustomobject]@{ Status = 'Unknown'; Best = $null; Ranked = @(); Integrity = $null }
        $best = $null
        $Evidence = [pscustomobject]@{ Request = $request; Grammar = $grammar; Candidates = $Evidence.Candidates; Guess = $null }
    }

    $status = 'Unknown'
    $guess = $null
    $ignored = @()
    $pending = [System.Collections.Generic.List[string]]::new()
    $fromHabit = [System.Collections.Generic.List[string]]::new()
    $grammarLexicon = Get-LambekGrammarLexicon -Language $language
    $parameters = [ordered]@{}
    $missing = @()
    $questions = [System.Collections.Generic.List[string]]::new()

    # Decision
    if ($selection.Status -eq 'Unknown') {
        # What was recognised is said, when it is not an order; an order not understood is asked again
        # (a sentence about anything is answered from what was told: its own answer says it, not this line)
        if ($act.Kind -ne 'Order' -and $act.Say -and $act.Rule -ne 'general') { $questions.Add($act.Say) }
        else { $questions.Add($lexicon.SentenceQuestion) }
    }
    elseif ($selection.Status -eq 'Ambiguous') {
        $status = 'Ambiguous'
        # The options worth offering: two, or three when the third gains enough information
        $offer = Get-LambekQuestionOption -Evidence $Evidence -Ranked $selection.Ranked
        $titles = @(foreach ($id in $offer.Actions) { Get-LambekTitle -Action (@($selection.Ranked | Where-Object { $_.Action.Id -eq $id })[0].Action) -Language $language })
        if ($titles.Count -ge 3 -and $lexicon.AmbiguityQuestion3) { $questions.Add(($lexicon.AmbiguityQuestion3 -f $titles[0], $titles[1], $titles[2])) }
        else { $questions.Add(($lexicon.AmbiguityQuestion -f $titles[0], $titles[1])) }
    }
    else {
        # Parameters (cached when the same request is scored many times)
        $id = $best.Action.Id
        if ($null -ne $ParameterCache -and $ParameterCache.ContainsKey($id)) {
            $filled = $ParameterCache[$id]
        }
        else {
            $filled = Get-LambekParameter -Action $best.Action -Request $request -Grammar $grammar
            if ($null -ne $ParameterCache) { $ParameterCache[$id] = $filled }
        }

        $parameters = $filled.Values
        $missing = $filled.Missing
        $asked = @($filled.Questions)

        # A pronoun in the place of the object the sentence lacks ("supprime-les", "delete them")
        # stands for the files of the step before: their place and their filters, never where they went
        $pronouns = @($lexicon.FollowUp['Pronouns'])
        $stands = $false
        $hasPronoun = @($request.Tokens | Where-Object { $_ -in $pronouns }).Count -gt 0
        # "copie-les dans D:\Archive": the pronoun says which files, so the one place said is where they go ("those in
        # D:\Archive" says where they are)
        if ($Referent -and $hasPronoun -and ($Referent.Contains('Path') -or $Referent.Contains('Source')) -and $parameters.Contains('Source') -and -not $parameters.Contains('Destination') -and
            @($best.Action.Parameters | Where-Object { $_.Name -eq 'Destination' }).Count -gt 0 -and @($request.Entities | Where-Object Type -EQ 'path').Count -eq 1 -and
            @($request.Tokens | Where-Object { $_ -in $pronouns -and (Test-LambekPointingWord -Word $_ -Language $language) }).Count -eq 0) {
            $parameters['Destination'] = $parameters['Source']
            $parameters.Remove('Source')
        }
        if ($Referent -and $hasPronoun -and 'o' -in @($grammar.Missing) -and -not ($parameters.Contains('Path') -or $parameters.Contains('Source'))) {
            $names = @($best.Action.Parameters | ForEach-Object { $_.Name })
            foreach ($name in $Referent.Keys) {
                $target = $name
                if ($name -eq 'Path' -and 'Path' -notin $names) { $target = 'Source' }
                if ($name -eq 'Source' -and 'Source' -notin $names) { $target = 'Path' }
                if ($target -notin $names -or $name -in 'Destination', 'NewName', 'Parent' -or $parameters.Contains($target)) { continue }
                $parameters[$target] = $Referent[$name]
                $stands = $true
            }
            # (an action on one file said whole, "renomme-le": its folder and its name together)
            $whole = @($best.Action.Parameters | Where-Object { $_['Found'] -and $_['Found'] -eq $_.Name -and $parameters.Contains($_.Name) })
            if ($whole.Count -eq 1 -and 'Path' -notin $names -and $Referent.Contains('Path') -and "$($parameters[$whole[0].Name])" -notmatch '[\\/]') {
                $parameters[$whole[0].Name] = "$(Join-Path -Path "$($Referent['Path'])" -ChildPath "$($parameters[$whole[0].Name])")"
            }
            $ordered = [ordered]@{}
            foreach ($parameter in $best.Action.Parameters) { if ($parameters.Contains($parameter.Name)) { $ordered[$parameter.Name] = $parameters[$parameter.Name] } }
            $parameters = $ordered
            $check = Get-LambekMissingParameter -Action $best.Action -Parameters $parameters -Language $language
            $missing = $check.Missing
            $asked = @($check.Questions)
        }

        # The folder its server gives a step that names none (Get-LambekFolderDoubt)
        if ($script:GivenFolder -and -not $parameters.Contains($script:GivenFolder.Name) -and @($best.Action.Parameters | Where-Object { $_.Name -eq $script:GivenFolder.Name }).Count -gt 0) {
            $parameters[$script:GivenFolder.Name] = $script:GivenFolder.Value
            $check = Get-LambekMissingParameter -Action $best.Action -Parameters $parameters -Language $language
            $missing = $check.Missing
            $asked = @($check.Questions)
        }

        # A place the user always gives the same ("to D:\Backup, as usual"), when the request leaves it out
        if ($Adapted) {
            foreach ($parameter in $best.Action.Parameters) {
                if (-not $parameter['Habit'] -or $parameters.Contains($parameter.Name)) { continue }
                $habit = Get-LambekHabit -ActionId $best.Action.Id -Name $parameter.Name
                if (-not $habit) { continue }
                $parameters[$parameter.Name] = $habit
                $fromHabit.Add($parameter.Name)
                $missing = @($missing | Where-Object { $_ -ne $parameter.Name })
                if ($parameter.ContainsKey('Question')) { $asked = @($asked | Where-Object { $_ -notin $parameter.Question.Values }) }
            }
        }

        # (a thing only another pack types is not asked for the action chosen: "Muestra los procesos en ejecucion",
        # its "en" a place of the files pack, asks for no files or folder)
        $own = @()
        if ($best -and $script:Packs.Contains("$($best.Pack)") -and $script:Packs["$($best.Pack)"].Types) { $own = @($script:Packs["$($best.Pack)"].Types.Keys) }
        $others = @($script:Packs.Values | Where-Object { $_.Name -ne "$($best.Pack)" -and $_.Types } | ForEach-Object { $_.Types.Keys })
        $foreign = @(for ($i = 0; $i -lt @($grammar.Missing).Count; $i++) {
                $base = @($grammar.Missing)[$i]
                if ($own.Count -gt 0 -and $base -notin $own -and $base -in $others) { $i }
            })
        # (only for a command that only reads: one that changes things, or code to write, is asked as before)
        if (-not ($best.Action.Risk -eq 'low' -and @($best.Action['Writes']).Where({ $_ }).Count -eq 0 -and $best.Action['Output'] -eq 'command')) { $foreign = @() }
        for ($i = 0; $i -lt @($grammar.Questions).Count; $i++) {
            $question = @($grammar.Questions)[$i]
            if ($i -in $foreign) { continue }
            if ($question -ne $lexicon.SentenceQuestion) { $questions.Add($question) }
        }
        # "Which files?" already asks what "from which folder?" would
        if ('o' -in @($grammar.Missing) -and $best.Action.ContainsKey('RequireOneOf')) {
            $asked = @($asked | Where-Object { $_ -notin @($best.Action.RequireOneOf.Question.Values) })
        }
        foreach ($question in $asked) {
            if (-not $questions.Contains($question)) { $questions.Add($question) }
        }

        # Safety guards: never act on a negation or an exclusion, never ignore a value
        $hasNegation = @($request.Words | Where-Object { $_ -in $lexicon.Negations }).Count -gt 0
        $hasExclusion = @($request.Words | Where-Object { $_ -in $lexicon.Exclusions }).Count -gt 0
        # An exception the action understood ("except the .log files") is a filter, not a doubt
        $exceptions = @($best.Action.Parameters | Where-Object { $_.ContainsKey('After') -and @($_.After | Where-Object { $_ -in $lexicon.Exclusions }).Count -gt 0 })
        if ($hasExclusion -and @($exceptions | Where-Object { $parameters.Contains($_.Name) }).Count -gt 0) { $hasExclusion = $false }

        if ($hasNegation) {
            $questions.Insert(0, $lexicon.NegationQuestion)
        }
        if ($hasExclusion) {
            $questions.Insert(0, $lexicon.ExclusionQuestion)
        }
        # A change on an unsure request ("supprime peut-etre les .log") is never made: Lambek asks first, with the
        # request said without the doubt to send as it is, or nothing done (a reading changes nothing, so it goes on)
        if ($best.Action.Risk -ne 'low') { $doubt = Get-LambekDoubt -Text $request.Original -Language $language }
        if ($doubt) {
            $questions.Insert(0, ($lexicon.DoubtQuestion -f $doubt.Word))
        }
        if ($filled.Unused.Count -gt 0) {
            $questions.Add(($lexicon.UnusedQuestion -f ($filled.Unused -join ', ')))
        }

        # A missing part the parameters already hold: a folder alone stands for the files in it
        # ("delete everything in C:\Temp"), a second folder is the place ("my downloads on the desktop")
        $isSentence = $grammar.IsSentence
        $held = @{ o = @('Path', 'Source'); p = @('Destination') }
        # (the pronoun took the files of the step before, by their kind or their name when no folder was said)
        if ($stands) { $held.o = @($best.Action.Parameters | ForEach-Object { $_.Name } | Where-Object { $_ -ne 'Destination' }) }
        $gaps = @($grammar.Missing)
        # A folder stands for the files in it only when no unknown word could be those files ("delete the screenshots in C:\A")
        if ($Evidence.PSObject.Properties['Guess'] -and $Evidence.Guess) { $held.Remove('o') }
        $covered = @(for ($i = 0; $i -lt $gaps.Count; $i++) {
                $names = $held[$gaps[$i]]
                if ($names -and @($names | Where-Object { $parameters.Contains($_) }).Count -gt 0) { $i }
            })
        if (-not $isSentence -and $gaps.Count -gt 0 -and $covered.Count -eq $gaps.Count) {
            $isSentence = $true
            foreach ($i in $covered) { [void] $questions.Remove($grammar.Questions[$i]) }
            $implied = @($covered | ForEach-Object { $gaps[$_] })
        }

        # A request that only reads, whose only gaps are things of another pack, is whole for the pack chosen
        if (-not $isSentence -and $gaps.Count -gt 0 -and $foreign.Count -eq $gaps.Count) {
            $isSentence = $true
        }

        # A request that only reads may also read as a sentence with any thing as a place ("the errors in the system
        # log"). A change never rests on this wider reading (creating is of low risk, but it writes): asked, as before
        if (-not $isSentence -and $best.Action.Risk -eq 'low' -and @($best.Action['Writes']).Where({ $_ }).Count -eq 0) {
            $wide = $false
            # (too many readings to check: no sentence, as before)
            try { $wide = (Resolve-LambekGrammar -Request $request -Places -SentenceOnly).IsSentence }
            catch { Write-Verbose "Wider reading: $_" }
            if ($wide) {
                $isSentence = $true
                foreach ($question in @($grammar.Questions)) { [void] $questions.Remove($question) }
            }
        }

        # "the files in the zork folder", a folder Lambek does not know: which one is asked, never the files of them all
        if ($best.Action.Risk -eq 'low' -and -not ($parameters.Contains('Path') -or $parameters.Contains('Source')) -and $script:Packs.Contains("$($best.Pack)") -and
            @($best.Action.Parameters | Where-Object { $_.Name -eq 'Path' }).Count -gt 0 -and (Test-LambekFolderSaid -Request $request)) {
            $isSentence = $false
            $which = Get-LambekGrammarLexicon -Language $language
            $ask = if ($which.Questions) { $which.Questions['d'] }
            if ($ask -and -not $questions.Contains($ask)) {
                foreach ($question in @($grammar.Questions)) { [void] $questions.Remove($question) }
                $questions.Add($ask)
            }
        }

        $status = 'Ready'
        if (-not $isSentence -or $missing.Count -gt 0 -or $hasNegation -or $hasExclusion -or $doubt -or $filled.Unused.Count -gt 0) {
            $status = 'NeedsInput'
        }
        if ($status -eq 'NeedsInput' -and $questions.Count -eq 0) {
            $questions.Add($lexicon.RephraseQuestion)
        }

        # Every word counts: an action that changes things never runs past a word that narrows the files
        # but gives no value ("delete the old files": old how? "delete the temporary files": temporary?)
        if ($status -eq 'Ready' -and $best.Action.Risk -ne 'low') {
            $consumed = [System.Collections.Generic.HashSet[string]]::new()
            # Words the action itself means ("free up space": space is what it frees)
            foreach ($word in @($best.Action['Uses'])) { if ($word) { [void] $consumed.Add($word) } }
            # ("supprime tout les fichiers .tmp": the word that says all of them narrows nothing)
            if ($best.Action['Which']) { foreach ($word in @($best.Action['Which']['All'])) { if ($word) { [void] $consumed.Add($word) } } }
            foreach ($parameter in $best.Action.Parameters) {
                if (-not $parameters.Contains($parameter.Name)) { continue }
                if ($parameter.ContainsKey('After')) { foreach ($word in $parameter.After) { [void] $consumed.Add($word) } }
                if ($parameter.ContainsKey('Words')) { foreach ($word in $parameter.Words.Keys) { [void] $consumed.Add($word) } }
            }
            foreach ($item in $grammar.Assignment) {
                if ($item.Word -match '^_' -or $item.Type -notin 'o o^l', 'o^r o' -or $consumed.Contains($item.Word)) { continue }

                # The value it asks for: the parameter that follows this word ("old" -> older than), else its meaning
                $status = 'NeedsInput'
                $owner = @($best.Action.Parameters | Where-Object { $_.ContainsKey('After') -and $_.ContainsKey('Entities') -and $item.Word -in $_.After -and -not $parameters.Contains($_.Name) }) | Select-Object -First 1
                if ($owner) {
                    $pending.Add($owner.Name)
                    $base = (ConvertFrom-LambekType -Type @($grammarLexicon.Words["_$(@($owner.Entities)[0])_"])[0])[0].Base
                    if ($grammarLexicon.Questions.ContainsKey($base)) { $questions.Add($grammarLexicon.Questions[$base]) }
                    else { $questions.Add(($lexicon.GuessOpenQuestion -f (Get-LambekSaidWord -Text $request.Original -Word $item.Word))) }
                }
                else {
                    $questions.Add(($lexicon.GuessOpenQuestion -f (Get-LambekSaidWord -Text $request.Original -Word $item.Word)))
                }
                break
            }
        }

        # "list the files in another folder": the folder Lambek takes when none is said is not the one meant, so it is asked
        $folder = @($best.Action.Parameters | Where-Object { $_['Fallback'] -and 'path' -in @($_['Entities']) -and -not $parameters.Contains($_.Name) }) | Select-Object -First 1
        if ($status -eq 'Ready' -and $folder -and $grammarLexicon.Questions.ContainsKey('d') -and (Test-LambekOtherPlace -Text $request.Original -Language $language)) {
            $status = 'NeedsInput'
            $pending.Add($folder.Name)
            $questions.Add($grammarLexicon.Questions['d'])
        }

        # Words taken as free text ("create note title Groceries for Sunday") are used, not unknown
        $freeText = @($best.Action.Parameters | Where-Object { $_.ContainsKey('Free') -and $_.Free -and $parameters.Contains($_.Name) } | ForEach-Object { ConvertTo-LambekNormalizedText -Text ([string] $parameters[$_.Name]) }) -join ' '
        $chosen = @($best.Action.Parameters | Where-Object { $_.ContainsKey('Words') -and $parameters.Contains($_.Name) } | ForEach-Object { $_.Words.Keys })
        $unplaced = @($grammar.Unknown | Select-Object -Unique | Where-Object { $_ -notin $chosen -and " $freeText " -notlike "* $_ *" -and " $freeText " -notlike "* $($_)s *" })
        # (a word joined by hyphens was not read: "delete read-only files" asks what "read-only" means)
        if ($request.PSObject.Properties['Joined']) { $unplaced = @($unplaced) + @($request.Joined | Where-Object { $_ -and " $freeText " -notlike "* $_ *" }) }
        # An action that may mean something else when a word is left over ("the nginx log" is not Lambek's own log):
        # the parameter it names is asked, with its choices, even when the words seemed to give it
        if ($status -eq 'Ready' -and $unplaced.Count -gt 0 -and $best.Action.ContainsKey('Unsure')) {
            $unsure = @($best.Action.Parameters | Where-Object { $_.Name -eq $best.Action.Unsure })[0]
            [void] $parameters.Remove($unsure.Name)
            $status = 'NeedsInput'
            $missing = @($missing) + $unsure.Name
            $text = $unsure.Question['en']
            if ($unsure.Question.ContainsKey($language)) { $text = $unsure.Question[$language] }
            $questions.Add($text)
        }
        if ($status -eq 'Ready' -and $unplaced.Count -gt 0 -and $best.Action.Risk -ne 'low') {
            $status = 'NeedsInput'
            $guess = Get-LambekTypeGuess -Request $request -Grammar $grammar -Keeping
            $token = $unplaced[0]
            if ($guess) { $token = $guess.Token }
            $questions.Add(($lexicon.GuessOpenQuestion -f (Get-LambekSaidWord -Text $request.Original -Word $token)))
        }
        # A reading goes on past a word it cannot use, since it changes nothing, but it says so with what it found:
        # "show the files modified today" is never answered with all the files as if they were those of today
        if ($status -eq 'Ready' -and $best.Action.Risk -eq 'low' -and @($best.Action['Writes']).Where({ $_ }).Count -eq 0) {
            # ("affiche moi tout les fichiers": a word that says all of them narrows nothing)
            $every = @($script:Packs.Values | ForEach-Object { $_.Actions } | Where-Object { $_['Which'] } | ForEach-Object { $_['Which']['All'] })
            $narrowing = @($grammar.Assignment | Where-Object { $_.Word -notmatch '^_' -and $_.Type -in 'o o^l', 'o^r o' } | ForEach-Object { $_.Word })
            $ignored = @(@($unplaced) + $narrowing | Select-Object -Unique | Where-Object { $_ -notin $every } | ForEach-Object {
                    # (the word as it was written, "modifies", from the one it is read as)
                    $at = [array]::IndexOf(@($request.Words), $_)
                    $token = $(if ($at -ge 0 -and @($request.Tokens).Count -eq @($request.Words).Count) { @($request.Tokens)[$at] } else { $_ })
                    Get-LambekSaidWord -Text $request.Original -Word $token
                })
            # (the verb of the sentence and its subject narrow nothing: "which files take the most space", "sais-tu lister...")
            if ($ignored.Count -gt 0) {
                $model = Get-LambekFormModel -Language $language
                $idle = @(if ($model) { $model.ReadText($request.Original) | Where-Object { "$($_.Upos)" -eq 'PRON' -or ("$($_.Upos)" -in 'VERB', 'AUX' -and "|$($_.Feats)|" -like '*|VerbForm=Fin|*') } | ForEach-Object { "$($_.Form)" } })
                $ignored = @($ignored | Where-Object { $_ -notin $idle })
            }
        }
    }

    # The thing the order acts on names no file, as far as Lambek learned (Data/Forms, things), while the action chosen
    # takes files: what it means is the one thing to ask. "Create a new package in a custom output directory" asks what
    # "package" means, not which files nor in which folder. Only a question for another, never an action
    if ($best -and $status -in 'NeedsInput', 'Ambiguous' -and
        @($request.Words | Where-Object { $_ -in $lexicon.Negations -or $_ -in $lexicon.Exclusions }).Count -eq 0 -and -not (Get-LambekDoubt -Text $request.Original -Language $language)) {
        $strange = Get-LambekStrangeThing -Request $request -Grammar $grammar -Action $best.Action
        if ($strange) {
            $status = 'NeedsInput'
            $questions.Clear()
            $questions.Add(($lexicon.GuessOpenQuestion -f (Get-LambekSaidWord -Text $request.Original -Word $strange)))
        }
    }

    # An order for another time, for someone else, or under a condition is no order to do now, even one that only
    # reads: "hier, Paul a voulu afficher...", "affiche ... seulement si la sauvegarde est verifiee". Lambek asks
    if ($status -eq 'Ready') {
        $frame = Get-LambekRequestFrame -Request $request -Grammar $grammar
        if ($frame) {
            $status = 'NeedsInput'
            $questions.Add(($lexicon.FrameQuestion -f $frame))
        }
    }

    # A slip corrected into one word where the same word in another number was as near ("the largest fils": "file" or
    # "files", the largest one or how many?) never decides how many an action that changes things takes: when a value
    # came from the word being one (a parameter of the action taken from the singular, no number said), Lambek asks
    $fromSingular = $best -and @($best.Action.Parameters | Where-Object { $_.ContainsKey('Singular') -and $parameters.Contains($_.Name) }).Count -gt 0
    $fromOne = $fromSingular -and @($request.Entities | Where-Object Type -EQ 'number').Count -eq 0
    if ($status -eq 'Ready' -and $fromOne -and $best.Action.Risk -ne 'low' -and $request.PSObject.Properties['Corrections']) {
        foreach ($correction in @($request.Corrections)) {
            if (-not $correction -or $correction.PSObject.Properties['Sense']) { continue }
            $other = Get-LambekNumberUnsaid -Token $correction.From -Word $correction.To -Language $language
            if (-not $other) { continue }
            $status = 'NeedsInput'
            $questions.Add(($lexicon.GuessQuestion -f $correction.From, "$($correction.To) $($lexicon.Answer.Or) $other"))
            break
        }
    }

    # A word the grammar does not know, where the sentence needs one: ask what it means,
    # with the actions whose verb has the type the equation gave it ("purge" is s o^l, like delete or list)
    if (-not $guess -and $status -ne 'Ready' -and $Evidence.PSObject.Properties['Guess'] -and $Evidence.Guess) {
        $guess = $Evidence.Guess
        $options = @()
        if ($guess.IsAction) {
            # Only the actions that can take every value of the request ("the .log files in C:\Temp" is not something to create)
            $values = @($request.Entities | ForEach-Object { $_.Type } | Select-Object -Unique)
            $fitting = @($selection.Ranked | Where-Object {
                    $accepted = @($_.Action.Parameters | Where-Object { $_.ContainsKey('Entities') } | ForEach-Object { $_.Entities })
                    @($values | Where-Object { $_ -notin $accepted }).Count -eq 0
                })
            if ($fitting.Count -eq 0) { $fitting = @($selection.Ranked) }
            # Then first the actions the request already gives everything they need ("free" needs a size)
            $fitting = @($fitting | Sort-Object -Stable {
                    $needed = @($_.Action.Parameters | Where-Object { $_.ContainsKey('Required') -and $_.Required -and $_.ContainsKey('Entities') })
                    @($needed | Where-Object { @($_.Entities | Where-Object { $_ -in $values }).Count -eq 0 }).Count
                })
            $options = @(foreach ($candidate in $fitting) {
                    $verb = Get-LambekActionVerb -Action $candidate.Action -Language $language -Types $guess.Types
                    if ($verb) { $verb }
                }) | Select-Object -Unique -First 3
            $options = @($options)
        }
        $questions.Clear()
        if ($options.Count -gt 1) {
            $list = ($options[0..($options.Count - 2)] -join ', ') + " $($lexicon.Answer.Or) " + $options[-1]
            $questions.Add(($lexicon.GuessQuestion -f $guess.Token, $list))
        }
        else {
            $questions.Add(($lexicon.GuessOpenQuestion -f (Get-LambekSaidWord -Text $request.Original -Word $guess.Token)))
        }
    }

    # Card hash: action and parameters only, so it does not depend on wording or language
    $cardHash = $null
    if ($status -eq 'Ready') {
        $cardHash = Get-LambekCardHash -ActionId $best.Action.Id -Parameters $parameters
    }

    # Intent Card
    $actionId = $null
    $title = $null
    $risk = $null
    $pack = $null
    $confidence = 0.0
    if ($null -ne $best) {
        $actionId = $best.Action.Id
        $title = Get-LambekTitle -Action $best.Action -Language $language
        $risk = $best.Action.Risk
        $pack = $best.Pack
        $confidence = [math]::Round($best.Score, 4)
    }

    $top = foreach ($candidate in ($selection.Ranked | Select-Object -First 3)) {
        [pscustomobject]@{
            Action  = $candidate.Action.Id
            Score   = [math]::Round($candidate.Score, 4)
            Grammar = $candidate.Grammar
            Text    = [math]::Round($candidate.Text, 4)
        }
    }

    [pscustomobject]@{
        PSTypeName  = 'Lambek.IntentCard'
        Status      = $status
        Act         = $act.Kind
        ActSay      = $(if ($act.Rule -eq 'unresolved') { $act.Say } else { $null })
        Statement   = $statement
        Asked       = $recall
        Action      = $actionId
        Title       = $title
        Pack        = $pack
        Risk        = $risk
        Confidence  = $confidence
        Parameters  = $parameters
        Missing     = @($missing)
        Questions   = $questions.ToArray()
        Language    = $language
        Original    = $request.Original
        IsSentence  = $grammar.IsSentence
        Types       = $grammar.Types
        Implied     = $implied
        Guess       = $guess
        Integrity   = $selection.Integrity
        Readings    = $grammar.Readings
        Head        = $(if ($grammar.PSObject.Properties['Head']) { $grammar.Head } else { $null })
        Meaning     = $(if ($Evidence.PSObject.Properties['Meaning']) { @($Evidence.Meaning) } else { @() })
        Rows        = @(Get-LambekSignalRow -Evidence $Evidence)
        Pending     = $pending.ToArray()
        FromHabit   = $fromHabit.ToArray()
        Ignored     = @($ignored)
        # The word that left the request unsure, and the request said without it
        Doubt       = $doubt
        Candidates  = @($top)
        RequestHash = $request.Hash
        CardHash    = $cardHash
    }
}
