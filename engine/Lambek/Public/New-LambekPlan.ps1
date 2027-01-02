function New-LambekPlan {
    <#
    .SYNOPSIS
        Compiles a request into a validated plan: Action Cards, dependency graph, order, and checked scripts.
    .EXAMPLE
        New-LambekPlan 'create the folder D:\Archive then move the .log files in C:\Temp to D:\Archive'
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Builds a plan in memory and changes nothing on the system.')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, ValueFromPipeline, Position = 0)]
        [ValidateLength(1, 4000)]
        [string] $Text,

        [AllowEmptyCollection()]
        [ValidatePattern('^\d+->\d+$')]
        [string[]] $Dependency = @(),

        # The parameters of the files a conversation is about, for a pronoun in the first step
        [System.Collections.IDictionary] $Referent,

        # Read the text alone, without the memory: no "like last time", no "did you mean"
        [switch] $NoRecall,

        # Read the text as it is, without looking for the request inside the words said around it
        [switch] $Bare
    )

    process {
        Start-LambekLoading
        # A new message: what the one before read is forgotten (a plan made inside this one keeps what it read)
        # (and the message as it was typed is kept, for a word a repair made never to pass for one the user wrote)
        # "... on WIN01", "... on all servers": the servers of the inventory the request names are set aside, and the
        # request is read without them (nothing changes without an inventory, or when no server is named)
        if ($script:PlanDepth -eq 0 -and -not $script:ReadingTargets) {
            $targeted = Get-LambekTargetedPlan -Text $Text -Dependency $Dependency -Referent $Referent -NoRecall:$NoRecall -Bare:$Bare
            if ($targeted) { return $targeted }
        }

        if ($script:PlanDepth -eq 0) { Clear-LambekReadCache; $script:Typed = $Text }
        $script:PlanDepth++
        try {
            # "slt", "cmt tu vas", "la capitalle": what was typed fast is read as it was meant, and the plan says so
            $typing = Repair-LambekTyping -Text $Text -Language $script:LanguageHint
            $Text = $typing.Text

            # "list the files in C:\Temp without deleting them": what is not to be done is never the order. The request is
            # read without it, and kept as it is when its action never does that; else it is asked, never forgotten
            if ($script:PlanDepth -eq 1 -and -not $Bare) {
                $without = Resolve-LambekWithout -Text $Text
                if ($without) { return $without }
            }

            # "euh, efface les fichiers .tmp stp", "could you delete the .log files, thanks": when the sentence as it
            # was written makes no plan, the request without the words said around it is read too, and its plan is
            # kept only when it is ready to act (what was understood before stays as it was: "salut, tu vas bien ?")
            if ($script:PlanDepth -eq 1 -and -not $Bare) {
                $spoken = ConvertTo-LambekBareRequest -Text $Text
                if ($spoken -cne $Text) {
                    $plan = New-LambekPlan -Text $Text -Dependency $Dependency -Referent $Referent -NoRecall:$NoRecall -Bare
                    if ($plan.Status -ne 'Ready') {
                        # (a thing told forgotten by the request without those words is said: "please forget that Rex
                        # is a dog" has forgotten it, and that is never left unsaid)
                        $script:ForgotNow = $false
                        $barePlan = New-LambekPlan -Text $spoken -Dependency $Dependency -Referent $Referent -NoRecall:$NoRecall -Bare
                        if ($script:ForgotNow) { return $barePlan }
                        if ($barePlan.Status -eq 'Ready' -and @($barePlan.Steps | Where-Object { $_.Action }).Count -gt 0) { return $barePlan }
                    }
                    return $plan
                }
            }

            # "ma soeur en a 2", "je fais quoi ?": read as "ma soeur a 2 chats", "qu'est-ce que je fais ?"
            $heard = $Text
            if (-not $NoRecall) { $Text = ConvertTo-LambekPlainSentence -Text $Text }

            # "comme la derniere fois": the plan comes from the memory
            if (-not $NoRecall) {
                $recalled = Resolve-LambekRecall -Text $Text
                if ($recalled) { return $recalled }
            }

            # "je sais pas", "I did not understand": the user is lost, and that is no thing told
            if (-not $NoRecall) {
                $lost = Resolve-LambekLost -Text $Text
                if ($lost) { return ConvertTo-LambekReplyPlan -Text $Text -Language $lost.Language -Reply $lost.Reply -Spoken }
            }

            # What the message is (an order, a fact, a question about the world, a story asked...), before any reader
            # reads it: the router of acts only proposes, the readers still decide
            $route = $null
            # (an order on files the readers set aside because it names no files: "make me a coffee")
            $setAside = $false
            if (-not $NoRecall) { $route = Get-LambekRoute -Text $Text }

            # "que veut dire purge ?", "combien font 3/7 + 2/5": the dictionaries or the calculation answer, nothing is planned
            if (-not $NoRecall) {
                # "oublie que Rex est un chien": that thing told alone is forgotten, with what was concluded from it
                $forgot = Resolve-LambekForget -Text $Text
                if ($forgot) { return ConvertTo-LambekReplyPlan -Text $Text -Language $forgot.Language -Reply $forgot.Reply -Spoken }
                # "il est mort quand ?", "et de l'Italie ?": a question that leans on the one about the world just before it
                $thread = $(if ($script:LastWorld) { Resolve-LambekWorldThread -Text $heard })
                if ($thread) {
                    $script:LastWorld.Text = $thread.Text
                    $script:LastWorld.Leaned = $true
                    return ConvertTo-LambekReplyPlan -Text $Text -Language $thread.Language -Reply (Confirm-LambekProof -Reply $thread.Reply -Language $thread.Language) -Spoken
                }
                # "combien de chats avons-nous ?", "pourquoi ?" (after an answer from what was told): answered from what was told.
                # Anything else said, a "pourquoi ?" after it is no longer about that answer
                $told = Resolve-LambekToldQuestion -Text $Text
                if (-not $told) { Set-LambekLastProof }
                # "quelle est la capitale du Nigeria ?", "who wrote Hamlet?": what Lambek read in Wikidata, with where it read it
                # ("combien d'habitants a la Belgique ?" reads as a count of what was told, too: Wikidata answers it first,
                # and says what was told about it)
                if (-not $told -or ($told.Asked.PSObject.Properties['Kind'] -and $told.Asked.Kind -eq 'count')) {
                    $fact = Resolve-LambekFact -Text $Text
                    if ($fact) { return ConvertTo-LambekReplyPlan -Text $Text -Language $fact.Language -Reply (Confirm-LambekProof -Reply $fact.Reply -Language $fact.Language) -Spoken }
                }
                # "cherche mon cv", "ou est mon cv ?": a file of the user's own; "j'ai combien de photos ?": how many they have
                $own = Resolve-LambekOwnFile -Text $Text
                if (-not $own) { $own = Resolve-LambekOwnCount -Text $Text }
                # "quels services tournent ?", "est-ce que nginx tourne ?", "il reste combien de place ?": shown, as an order would
                if (-not $own) { $own = Resolve-LambekStateQuestion -Text $Text }
                if ($own) { return $own }
                # "combien de fichiers dans C:\Temp ?": how many, said by the list of them
                $many = Resolve-LambekHowManyFile -Text $Text
                if ($many) { return $many }
                # "what is in my Downloads folder?": the files there
                $held = Resolve-LambekPlaceQuestion -Text $Text
                if ($held) { return $held }
                # "Marie a 2 ans de plus que Paul... quel age a Marie ?", "qui est au milieu ?": solved and checked
                $problem = Resolve-LambekProblem -Text $Text
                if ($problem) { return ConvertTo-LambekReplyPlan -Text $Text -Language $problem.Language -Reply $problem.Reply -Spoken }
                # "Rex est plus grand que Max... Rex est-il plus grand que Tom ?": kept as told, and answered with the way from
                # one to the other
                $compared = Resolve-LambekComparison -Text $Text
                if ($compared) {
                    if (@($compared.Facts).Count -gt 0) { Add-LambekTold -Plan ([pscustomobject]@{ Steps = @($compared.Facts | ForEach-Object { [pscustomobject]@{ Statement = $_ } }) }) }
                    $reply = Confirm-LambekProof -Reply $compared.Reply -Language $compared.Language
                    return ConvertTo-LambekReplyPlan -Text $Text -Language $compared.Language -Reply $reply -Spoken
                }
                # "au moins trois chats sont noirs... au moins deux chats sont-ils noirs ?": how many of a kind are so
                $counted = Resolve-LambekCount -Text $Text
                if ($counted) {
                    if (@($counted.Facts).Count -gt 0) { Add-LambekTold -Plan ([pscustomobject]@{ Steps = @($counted.Facts | ForEach-Object { [pscustomobject]@{ Statement = $_ } }) }) }
                    $reply = Confirm-LambekProof -Reply $counted.Reply -Language $counted.Language
                    return ConvertTo-LambekReplyPlan -Text $Text -Language $counted.Language -Reply $reply -Spoken
                }
                # "il y a 3 chats... combien y a-t-il de chats ?": how many there are of a thing, told and asked
                $there = Resolve-LambekExist -Text $Text
                if ($there) {
                    if (@($there.Facts).Count -gt 0) { Add-LambekTold -Plan ([pscustomobject]@{ Steps = @($there.Facts | ForEach-Object { [pscustomobject]@{ Statement = $_ } }) }) }
                    return ConvertTo-LambekReplyPlan -Text $Text -Language $there.Language -Reply $there.Reply -Spoken
                }
                # "tous les chats de ma soeur sont noirs... Minou est-il noir ?": kept as told, and answered yes, no, or that it
                # cannot be known, with what the answer rests on
                $category = Resolve-LambekCategory -Text $Text
                # (neither yes nor no from what was told of kinds: the question may be about the world, the one Lambek read
                # or the one that was told)
                if ($category -and @($category.Facts).Count -eq 0 -and -not ($category.PSObject.Properties['Settled'] -and $category.Settled)) {
                    $asked = Resolve-LambekWorldQuestion -Text $Text -Language $category.Language
                    if (-not $asked) { $asked = Resolve-LambekReducedQuestion -Text $Text -Language $category.Language }
                    if ($asked) { return ConvertTo-LambekReplyPlan -Text $Text -Language $asked.Language -Reply $asked.Reply -Spoken }
                }
                if ($category) {
                    if (@($category.Facts).Count -gt 0) { Add-LambekTold -Plan ([pscustomobject]@{ Steps = @($category.Facts | ForEach-Object { [pscustomobject]@{ Statement = $_ } }) }) }
                    $reply = Confirm-LambekProof -Reply $category.Reply -Language $category.Language
                    # ("Minou, Tom et Felix sont mes chats" after "j'ai 2 chats": more named as his than he has, said)
                    if (@($category.Facts).Count -gt 0) {
                        $clash = Get-LambekCountClash -Told @($category.Facts) -Language $category.Language
                        if ($clash) { $reply = "$reply`n$clash" }
                    }
                    return ConvertTo-LambekReplyPlan -Text $Text -Language $category.Language -Reply $reply -Spoken
                }
                # "et si Tweety etait un pingouin ?": a world imagined, where what would change is said; nothing told changes
                $imagined = Resolve-LambekImagine -Text $Text
                if ($imagined) { return ConvertTo-LambekReplyPlan -Text $Text -Language $imagined.Language -Reply (Confirm-LambekProof -Reply $imagined.Reply -Language $imagined.Language) -Spoken }
                # "pourquoi la route est mouillee ?": what it follows from, else what may explain it, and how to tell
                $why = Resolve-LambekWhy -Text $Text
                if ($why) { return ConvertTo-LambekReplyPlan -Text $Text -Language $why.Language -Reply $why.Reply -Spoken }
                $definition = Resolve-LambekDefinition -Text $Text
                if ($definition) { return ConvertTo-LambekReplyPlan -Text $Text -Language $definition.Language -Reply (Format-LambekDefinition -Definition $definition) }
                $calculation = Resolve-LambekCalculation -Text $Text
                if ($calculation) { return ConvertTo-LambekReplyPlan -Text $Text -Language $calculation.Language -Reply $calculation.Answer }
                if ($told) { return ConvertTo-LambekReplyPlan -Text $Text -Language $told.Language -Asked $told.Asked }
            }

            $steps = [System.Collections.Generic.List[object]]::new()
            $proposal = $null
            $trace = [System.Collections.Generic.List[object]]::new()
            $clock = [System.Diagnostics.Stopwatch]::StartNew()

            # One Action Card per clause
            Send-LambekProgress -Stage 'Split'
            # A compound task of a pack ("nettoie C:\Temp") is its steps; anything else is split into its clauses
            $method = Expand-LambekMethod -Text $Text
            if ($method) { $clauses = @($method.Steps) }
            else {
                # (a folder and a file in it, said in one sentence, are two steps)
                $clauses = @(Split-LambekInside -Text $Text)
                if ($clauses.Count -eq 0) { $clauses = @(Split-LambekClause -Text $Text) }
                # ("..." has no clause to cut: it is read as it is written)
                if ($clauses.Count -eq 0) { $clauses = @($Text) }
                # (a message that ends with a question mark asks in each of its parts: "Quem foi a princesa da Tailandia
                # e parceira romantica de um cidadao americano?" tells nothing in its first part)
                if ($clauses.Count -gt 1 -and $Text.TrimEnd() -match '[?\uFF1F]$') {
                    $clauses = @($clauses | ForEach-Object { if ($_ -is [string] -and $_.TrimEnd() -notmatch '[?.!\uFF1F]$') { "$($_.TrimEnd()) ?" } else { $_ } })
                }
            }
            # (the clauses of one message are read in the language of the message: "Hoy vamos a jugar al beisbol" alone
            # passes for English, and "del trabajo" after it for an order to delete)
            $spokenIn = 'auto'
            if (-not $method -and $clauses.Count -gt 1) { $spokenIn = (ConvertTo-LambekRequest -Text $Text).Language }
            Add-LambekTrace -Trace $trace -Clock $clock -Stage 'Split' -Detail "$($clauses.Count) step(s)"
            if (@($typing.Changes).Count -gt 0) {
                Add-LambekTrace -Trace $trace -Clock $clock -Stage 'Read' -Detail "typed: $((@($typing.Changes) | ForEach-Object { "$($_.From)->$($_.To)" }) -join ' ')"
            }
            # (what the router proposed is said with the reading of the first step)
            $routeDetail = ''
            if ($route) {
                $act = 'none'
                if ($route.Act) { $act = $route.Act }
                $routeDetail = ", act: $act (proposed $($route.Proposed), margin $($route.Margin))"
            }

            # "s'il pleut, ...": the condition read, kept for the clause after it, never told on its own
            $condition = $null
            for ($i = 0; $i -lt $clauses.Count; $i++) {
                $units = 3 * $clauses.Count + 2
                Send-LambekProgress -Stage 'Read' -Step ($i + 1) -Percent (100 * (1 + 3 * $i) / $units)
                # "...because...": this clause is the reason of the one before it
                # (compared as a character: a culture-aware comparison ignores control characters and would say yes to anything)
                $reason = $clauses[$i].Length -gt 0 -and $clauses[$i][0] -eq [char] 1
                if ($reason) { $clauses[$i] = $clauses[$i].Substring(1) }
                $conditional = $clauses[$i].Length -gt 0 -and $clauses[$i][0] -eq [char] 2
                if ($conditional) { $clauses[$i] = $clauses[$i].Substring(1) }
                # A vague word read with its threshold makes the clause read again, once, with the threshold said
                $read = $clauses[$i]
                $vague = $null
                for ($pass = 0; $pass -lt 2; $pass++) {
                    $request = ConvertTo-LambekRequest -Text $read -Language $spokenIn
                    # (what the user wrote, before a vague word was read again with its threshold)
                    if ($pass -eq 0) { $written = $request }
                    $words = @($request.Entities | ForEach-Object { $_.Type }) -join ', '
                    $detail = "$($request.Language), $($request.Terms.Count) term(s)"
                    if ($words) { $detail += ", entities: $words" }
                    if ($request.Corrections.Count -gt 0) { $detail += ", corrected: $(($request.Corrections | ForEach-Object { "$($_.From)->$($_.To)" }) -join ' ')" }
                    if ($i -eq 0 -and $pass -eq 0) { $detail += $routeDetail }
                    Add-LambekTrace -Trace $trace -Clock $clock -Stage 'Read' -Detail $detail -Step ($i + 1)

                    Send-LambekProgress -Stage 'Match' -Step ($i + 1) -Percent (100 * (2 + 3 * $i) / $units)
                    $card = $request | Resolve-LambekIntent -Referent $Referent
                    # An action is chosen only for an order: a message of one sentence the router reads as something
                    # told, naming no file, never becomes one ("Tom es muy particular con respecto a la ropa que
                    # lleva": "lleva" is no order to move files)
                    # (nor one it reads as a question about the world: "Quel est le premier single des Beatles a etre
                    # classe numero 1 ?" is no order to list files)
                    if ($route -and $route.Act -in 'Tell', 'World' -and -not $route.Files -and $clauses.Count -eq 1 -and
                        $card.PSObject.Properties['Action'] -and $card.Action -and $card.Act -eq 'Order') {
                        Add-LambekTrace -Trace $trace -Clock $clock -Stage 'Read' -Detail "no action: read as $($route.Act) ($($card.Action) left)" -Step ($i + 1)
                        $card.Action = $null
                        $card.Status = 'Unknown'
                        $card.Act = $(if ($route.Act -eq 'World') { 'Question' } else { 'Report' })
                    }
                    $grammar = 'does not reduce to s'
                    if ($card.IsSentence) { $grammar = 'reduces to s' }
                    Add-LambekTrace -Trace $trace -Clock $clock -Stage 'Type' -Detail "$($card.Types) $grammar" -Step ($i + 1)
                    $match = 'no action'
                    if ($card.Action) { $match = "$($card.Action) ($($card.Confidence))" }
                    Add-LambekTrace -Trace $trace -Clock $clock -Stage 'Match' -Detail "$match, $($card.Status)" -Step ($i + 1)

                    $step = [pscustomobject]@{
                        Step       = $i + 1
                        Clause     = $clauses[$i]
                        Language   = $card.Language
                        Status     = $card.Status
                        Act        = $card.Act
                        ActSay     = $card.ActSay
                        Statement  = $card.Statement
                        Asked      = $card.Asked
                        Confidence = $card.Confidence
                        Types      = $card.Types
                        Implied    = @($card.Implied)
                        Guess      = $card.Guess
                        Senses     = @($request.Corrections | Where-Object { $_.PSObject.Properties['Sense'] -and $_.Sense -in 'abbreviation', 'dictionary', 'form' })
                        Pending    = @($card.Pending)
                        FromHabit  = @($card.FromHabit)
                        Ignored    = @($card.Ignored)
                        Doubt      = $(if ($card.PSObject.Properties['Doubt']) { $card.Doubt })
                        Votes      = $(if ($card.Integrity) { $card.Integrity.Votes })
                        # How the step was read: the verb, the number of readings, the actions scored, the meaning computed
                        Reading    = [pscustomobject]@{ Head = $card.Head; Readings = $card.Readings; Candidates = @($card.Candidates); Integrity = $card.Integrity; Meaning = @($card.Meaning); Corrections = @(@($typing.Changes | Where-Object Sense -EQ 'spelling' | ForEach-Object { [pscustomobject]@{ From = $_.From; To = $_.To } }) + @($request.Corrections)); Rows = @($card.Rows); Borrowed = $request.Borrowed }
                        Action     = $card.Action
                        Risk       = $card.Risk
                        Parameters = $card.Parameters
                        Questions  = @($card.Questions)
                        Reads      = @()
                        Writes     = @()
                        Output     = $null
                        Script     = $null
                        Check      = $null
                        CardHash   = $card.CardHash
                    }

                    Send-LambekProgress -Stage 'Check' -Step ($i + 1) -Percent (100 * (3 + 3 * $i) / $units) -Types (Format-LambekShownType -Step $step)
                    # An action on files needs files (Test-LambekFileObject): "c'est quelle chanson celle-ci", "where is New
                    # Zealand located on a map" plan nothing
                    # (also an order that only asks what one word means, when nothing in it names files: "make me a
                    # coffee" asks no name for a file, it is no order on files)
                    $guessOnly = $false
                    # (and that the router does not read as an order either: "efface les vieux logs" stays one)
                    if ($step.Status -in 'NeedsInput', 'Ambiguous' -and @($step.Questions).Count -eq 1 -and $route -and $route.Proposed -and $route.Proposed -ne 'Order') {
                        $guessed = '^' + [regex]::Escape((Get-LambekLexicon -Language $step.Language).GuessOpenQuestion).Replace('\{0}', '.+') + '$'
                        $guessOnly = "$(@($step.Questions)[0])" -match $guessed
                    }
                    # (an action of another pack on a message about something else is not asked about either: "Detiene la musica")
                    $away = "$($step.Action)" -and "$($step.Action)" -notlike 'files.*' -and $route -and $route.Proposed -eq 'Elsewhere'
                    $aside = $step.Status -in 'NeedsInput', 'Ambiguous' -and "$($step.Action)" -notlike 'files.*' -and $route -and $route.Act -eq 'Elsewhere'
                    if (($step.Status -eq 'Ready' -or $guessOnly -or $aside) -and $step.Action -and
                        (-not (Test-LambekFileObject -Step $step -Request $written -Route $route) -or ($step.Status -eq 'Ready' -and (Test-LambekPurpose -Step $step -Request $written)))) {
                        Add-LambekTrace -Trace $trace -Clock $clock -Stage 'Match' -Detail "$($step.Action) set aside: no file named, or another order" -Step ($i + 1)
                        $step.Action = $null
                        $step.Status = 'Unknown'
                        $step.Confidence = 0.0
                        $step.Parameters = [ordered]@{}
                        $step.Questions = @((Get-LambekLexicon -Language $step.Language).SentenceQuestion)
                        if ($guessOnly -or $away) { $setAside = $true }
                    }
                    $step = Complete-LambekStep -Step $step

                    # "les gros fichiers": a reading takes the threshold at once and says it; a change asks first
                    if ($pass -gt 0 -or $vague -or ($request.PSObject.Properties['Proposal'] -and $request.Proposal)) { break }
                    $vague = Get-LambekVagueMeaning -Step $step -Clause $clauses[$i]
                    if (-not $vague -or $vague.Core) { break }
                    $read = $vague.Sentence
                }
                if ($vague) {
                    $step | Add-Member -NotePropertyName Vague -NotePropertyValue $vague -Force
                    $step.Clause = $clauses[$i]
                    if ($vague.Core -and $step.Status -ne 'Ready') {
                        $said = (Get-LambekLexicon -Language $step.Language).Answer
                        $step.Questions = @($said.VaguePropose -f $vague.Word, $vague.Shown)
                        if ($clauses.Count -eq 1 -and -not $proposal) { $proposal = [pscustomobject]@{ Word = "$($vague.Word) *"; From = $vague.Word; To = $vague.Shown; Text = $vague.Sentence } }
                    }
                }

                # A word the dictionary finds next to a known one (not its synonym) is only proposed: "By relocate, do you mean move?"
                if ($request.PSObject.Properties['Proposal'] -and $request.Proposal -and $step.Status -ne 'Ready') {
                    $step.Status = 'NeedsInput'
                    $step.Questions = @((Get-LambekLexicon -Language $step.Language).Answer.DictionaryPropose -f $request.Proposal.From, $request.Proposal.To)
                    if ($clauses.Count -eq 1) { $proposal = $request.Proposal }
                }
                # The reason is kept with the thing it is the reason of: because(E, R) in the logic
                if ($reason -and $steps.Count -gt 0 -and $step.Statement -and $steps[$steps.Count - 1].Statement) {
                    $step.Statement | Add-Member -NotePropertyName ReasonFor -NotePropertyValue $steps[$steps.Count - 1].Statement.Core -Force
                }
                # The condition is not a step: it waits for the clause it is the condition of
                # (a condition that could not be read leaves what follows it unread too: it is never told as if it always held)
                if ($conditional) { $condition = $(if ($step.Statement) { $step.Statement } else { $false }); continue }
                if ($condition -eq $false) { $step.Statement = $null; $condition = $null }
                if ($condition) {
                    if ($step.Statement) { Set-LambekCondition -Statement $step.Statement -Condition $condition }
                    else {
                        # An order on a condition is never planned to run: it is asked when the condition holds
                        $step.Status = 'NeedsInput'
                        $step.Questions = @((Get-LambekLexicon -Language $step.Language).Dialogue.Say['ConditionalOrder'])
                    }
                    $condition = $null
                }
                # (numbered as the steps kept: a condition is none)
                $step.Step = $steps.Count + 1
                $steps.Add($step)
                # What this clause told is known to the next one ("...mais elle travaille a Paris")
                if (-not $NoRecall) { Add-LambekTold -Plan ([pscustomobject]@{ Steps = @($step) }) }
                # The files this step is about are the referent of a pronoun in the next one
                if ($step.Action -and ($step.Parameters.Contains('Path') -or $step.Parameters.Contains('Source'))) { $Referent = $step.Parameters }
                if ($step.Script) {
                    $check = 'passed'
                    if (-not $step.Check.IsValid) { $check = 'blocked' }
                    $detail = "script written, AST firewall $check"
                    if ($step.Output -eq 'mcp') { $detail = "MCP call written, input schema $check" }
                    Add-LambekTrace -Trace $trace -Clock $clock -Stage 'Check' -Detail $detail -Step ($i + 1)
                }
            }

            Send-LambekProgress -Stage 'Order' -Percent (100 * (3 * $clauses.Count + 1) / (3 * $clauses.Count + 2))
            $plan = ConvertTo-LambekPlan -Text $Text -Steps $steps.ToArray() -Dependency $Dependency
            Add-LambekTrace -Trace $trace -Clock $clock -Stage 'Order' -Detail "$($plan.Edges.Count) dependency(ies), order $($plan.Order -join ', ')"
            $plan | Add-Member -NotePropertyName Trace -NotePropertyValue $trace.ToArray()
            if ($method) { $plan | Add-Member -NotePropertyName Method -NotePropertyValue $method }
            if ($proposal) {
                $plan | Add-Member -NotePropertyName Suggestion -NotePropertyValue $proposal.Text
                $plan | Add-Member -NotePropertyName Proposal -NotePropertyValue $proposal
            }

            if ($route) { $plan | Add-Member -NotePropertyName Route -NotePropertyValue $route }

            # Nothing any reader understood, and a question about one thing of the world, in any language: what Lambek
            # read in Wikidata, by the names Wikidata gives its properties ("Wer ist der Regisseur von Inception?")
            if (-not $NoRecall -and $clauses.Count -eq 1 -and $plan.Steps.Count -eq 1 -and -not ($plan.Steps[0].Action -or $plan.Steps[0].Guess)) {
                $world = Resolve-LambekWorldQuestion -Text $Text -Language $plan.Steps[0].Language
                if ($world) {
                    $reply = ConvertTo-LambekReplyPlan -Text $Text -Language $world.Language -Reply $world.Reply -Spoken
                    $reply.Trace = $trace.ToArray()
                    return $reply
                }
            }

            # The question reduced to s with the meanings its words showed in others ("when did the author who wrote Dune
            # die?"), over what was told and what Lambek read. It names its things and leaves no word unread: it goes before
            # an order that lacks something ("what did Zorg write?": a file to write), and after what was told in its words
            if (-not $NoRecall -and $clauses.Count -eq 1 -and $plan.Steps.Count -eq 1 -and $plan.Status -ne 'Ready') {
                $asked = Get-LambekQuestionLanguage -Text $Text -Language $plan.Steps[0].Language | ForEach-Object { Resolve-LambekReducedQuestion -Text $Text -Language $_ } | Select-Object -First 1
                if ($asked -and -not (Test-LambekToldKnown -Asked $plan.Steps[0].Asked)) {
                    Add-LambekTrace -Trace $trace -Clock $clock -Stage 'Type' -Detail "$($asked.Types) -> s"
                    $reply = ConvertTo-LambekReplyPlan -Text $Text -Language $asked.Language -Reply $asked.Reply -Spoken
                    $reply.Trace = $trace.ToArray()
                    return $reply
                }
            }

            # A fact of the world told in the same words ("Zorg a realise le film Blip"), which no reader has as a thing told,
            # or only takes for an order with things missing ("Zorg died in 1990": 1990 files)
            if (-not $NoRecall -and $clauses.Count -eq 1 -and $plan.Steps.Count -eq 1 -and $plan.Status -ne 'Ready' -and -not $plan.Steps[0].Statement -and -not $plan.Steps[0].Asked) {
                $telling = Get-LambekQuestionLanguage -Text $Text -Language $plan.Steps[0].Language | ForEach-Object { Resolve-LambekReducedTelling -Text $Text -Language $_ } | Select-Object -First 1
                if ($telling) {
                    Add-LambekTold -Plan ([pscustomobject]@{ Steps = @([pscustomobject]@{ Statement = $telling.Statement }) })
                    $reply = ConvertTo-LambekReplyPlan -Text $Text -Language $telling.Language -Reply $telling.Reply -Spoken
                    $reply.Trace = $trace.ToArray()
                    return $reply
                }
            }

            # Nothing the readers can act on, and the router knows what it is: "raconte-moi une blague", "envoie un mail
            # a Paul", "estoy cansado", a fact said in German. Said as such, rather than "I did not understand"
            # (when the readers themselves set aside an order on files that names none, the act the router proposes is
            # taken even where its two readings differ, for an order Lambek has no hold on or cannot do: "make me a
            # coffee")
            $routeSaid = $route
            if ($setAside -and $route -and -not $route.Act -and $route.Proposed -in 'Elsewhere', 'Open') {
                $routeSaid = $route.PSObject.Copy()
                $routeSaid.Act = $route.Proposed
            }
            $routed = Get-LambekRouteReply -Route $routeSaid -Plan $plan -Text $Text
            if ($routed) {
                $reply = ConvertTo-LambekReplyPlan -Text $Text -Language $plan.Steps[0].Language
                $reply.Trace = $trace.ToArray()
                $reply | Add-Member -NotePropertyName Route -NotePropertyValue $route
                $reply | Add-Member -NotePropertyName RouteReply -NotePropertyValue $routed
                return $reply
            }

            # Nothing read, but a question the language asks of one ("Es Heidi una cabra?", "Heidi ist eine Ziege?"), as its
            # treebanks read it, about what nobody told: it is not known, and it is said so, never "I did not understand"
            # (a question about what was told is answered from it where the language has the words to: Get-LambekToldAnswer)
            $recalls = $plan.Steps.Count -eq 1 -and $plan.Steps[0].Asked -and (Get-LambekLexicon -Language $plan.Steps[0].Language).Dialogue.Say['Recalled']
            if (-not $NoRecall -and $clauses.Count -eq 1 -and $plan.Steps.Count -eq 1 -and -not ($plan.Steps[0].Action -or $plan.Steps[0].Guess -or $plan.Steps[0].Statement -or $recalls)) {
                # (small talk keeps its own answer: "je suis incognito la ?")
                $asking = $(if (-not (Get-LambekTalk -Text $Text -Language $plan.Steps[0].Language)) { Get-LambekCategoryAsking -Text $Text -Language $plan.Steps[0].Language })
                if ($asking) {
                    $reply = ConvertTo-LambekReplyPlan -Text $Text -Language $plan.Steps[0].Language -Reply $asking -Spoken
                    $reply.Trace = $trace.ToArray()
                    return $reply
                }
            }

            # What the user told stays with the conversation
            if (-not $NoRecall) { Add-LambekTold -Plan $plan }

            # Nothing understood and not small talk: the closest request remembered, or the closest example
            if (-not $NoRecall -and $plan.Steps.Count -gt 0 -and @($plan.Steps | Where-Object { $_.Action -or $_.Guess }).Count -eq 0) {
                $language = $plan.Steps[0].Language
                # What is told or asked is not a request badly said: nothing is proposed in its place
                $told = @($plan.Steps | Where-Object { $_.Act -ne 'Order' }).Count -gt 0
                # (a verb after an article is read as a noun, so as no order: "forceer het verwijderen van bestanden". Not
                # when another verb says something of it: "het verwijderen van bestanden duurt lang")
                $noun = $told -and $plan.Steps.Count -eq 1 -and $plan.Steps[0].Act -eq 'Other'
                if ($noun) {
                    $model = Get-LambekFormModel -Language $language
                    if ($model) { $noun = @($model.ReadText($Text) | Select-Object -Skip 1 | Where-Object { $_.Upos -in 'VERB', 'AUX' -and "|$($_.Feats)|" -like '*|VerbForm=Fin|*' }).Count -eq 0 }
                }
                if ($noun) {
                    $nominal = Find-LambekNominalOrder -Text $Text -Language $language
                    if ($nominal) { $plan | Add-Member -NotePropertyName Suggestion -NotePropertyValue $nominal }
                }
                if (-not $told -and -not (Get-LambekTalk -Text $Text -Language $language)) {
                    # A request said with the noun of its action ("la eliminacion de archivos"): the same with its verb
                    $nominal = Find-LambekNominalOrder -Text $Text -Language $language
                    $suggestion = $null
                    if (-not $nominal) { $suggestion = Find-LambekSuggestion -Text $Text -Language $language }
                    # (never the example of what the request asks to prevent: "vermijd de verwijdering van bestanden")
                    if ($suggestion -and @([regex]::Matches($Text, '\p{L}+').Value | Where-Object { (Get-LambekVerbForce -Language $language -Word $_) -eq 'Prevents' }).Count -gt 0) { $suggestion = $null }
                    if ($nominal) { $plan | Add-Member -NotePropertyName Suggestion -NotePropertyValue $nominal }
                    elseif ($suggestion) {
                        # A typo can hide the language: the request it looks like tells it better
                        $plan | Add-Member -NotePropertyName Suggestion -NotePropertyValue $suggestion.Text
                        foreach ($step in $plan.Steps) { $step.Language = $suggestion.Language }
                    }
                    else {
                        # Still nothing: the optional proposer (a small transformer) may name an example of the action
                        # the request looks like. It is only a "did you mean": the user has to say it for it to be read.
                        # Only for what the router takes for an order: "when i came back from this place" asks for nothing
                        $proposed = $null
                        if (-not $route -or $route.Proposed -eq 'Order') { $proposed = Get-LambekProposal -Text $Text -Language $language }
                        # Never towards an action that changes files: a "yes" said too fast must stay harmless
                        $harmless = $proposed -and (Get-LambekAction -Id $proposed.Action).Action.Risk -eq 'low'
                        # (and only an example that shares a word with the request, other than the small words of the
                        # language: "describe the new football game rules" is no "generate a function")
                        $sharing = $false
                        if ($harmless -and $proposed.Example) {
                            $small = Get-LambekLexicon -Language $language
                            $mine = @([LambekTransformerText]::Words($Text) | Where-Object { -not $small.StopWords.Contains("$_") -and -not $small.GrammarWords.Contains("$_") })
                            $sharing = @([LambekTransformerText]::Words("$($proposed.Example)") | Where-Object { "$_" -in $mine }).Count -gt 0
                        }
                        if ($harmless -and $proposed.Example -and $sharing) {
                            $plan | Add-Member -NotePropertyName Suggestion -NotePropertyValue $proposed.Example
                            $plan | Add-Member -NotePropertyName Proposer -NotePropertyValue $proposed
                        }
                    }
                }
            }
            $plan
        }
        finally {
            $script:PlanDepth--
            if ($script:PlanDepth -eq 0) { $script:Typed = $null }
            # (a message that forgot something leaves not even its own reading kept: it names what it forgot)
            if ($script:PlanDepth -eq 0 -and $script:ForgotTold) { Clear-LambekReadCache }
        }
    }
}
