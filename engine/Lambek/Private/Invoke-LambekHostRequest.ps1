function Invoke-LambekHostRequest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Line,

        [Parameter(Mandatory)]
        [string] $AuditPath
    )

    $id = $null
    try {
        # Request: { "id": 1, "method": "ask", "params": { ... } }
        try {
            $request = $Line | ConvertFrom-Json -AsHashtable
        }
        catch {
            throw 'The request is not valid JSON.'
        }
        if ($request -isnot [hashtable] -or -not $request.ContainsKey('method')) {
            throw 'The request needs a method.'
        }

        $id = $request['id']
        $script:HostRequestId = $id
        $params = @{}
        if ($request.ContainsKey('params') -and $request.params -is [hashtable]) {
            $params = $request.params
        }
        $state = $script:HostState

        # The language of the chat, used when a message could be in any language
        $script:LanguageHint = $null
        $script:Incognito = $params['incognito'] -eq $true
        $hint = [string] $params['language']
        if ($hint -in (Get-LambekAvailableLanguage)) { $script:LanguageHint = $hint }

        switch ($request.method) {
            'ping' {
                $result = [ordered]@{ name = 'Lambek'; version = (Get-Module Lambek).Version.ToString() }
            }
            'categories' {
                $language = 'en'
                if ($params.ContainsKey('language')) { $language = [string] $params.language }
                $result = @(Get-LambekCategory -Language $language | ForEach-Object {
                        [ordered]@{ pack = $_.Pack; group = $_.Group; groupTitle = $_.GroupTitle; title = $_.Title; summary = $_.Summary; examples = @($_.Examples); actions = @($_.Actions) }
                    })
            }
            'mcp' {
                # A starter config the user can open and fill
                $path = $script:Mcp.ConfigPath
                if ($params.ContainsKey('create') -and $params.create -eq $true -and -not (Test-Path -LiteralPath $path)) {
                    New-Item -Path (Split-Path -Path $path -Parent) -ItemType Directory -Force | Out-Null
                    Set-Content -LiteralPath $path -Value "{`n  `"mcpServers`": {}`n}" -Encoding utf8NoBOM
                }
                if ($params.ContainsKey('refresh') -and $params.refresh -eq $true) {
                    Connect-LambekMcp -Path $script:Mcp.ConfigPath -Refresh | Out-Null
                }
                $result = [ordered]@{
                    config  = $script:Mcp.ConfigPath
                    exists  = (Test-Path -LiteralPath $script:Mcp.ConfigPath -PathType Leaf)
                    servers = @(Get-LambekMcpServer | ForEach-Object {
                            [ordered]@{
                                name    = $_.Name
                                status  = $_.Status
                                running = $_.Running
                                version = $_.Version
                                error   = $_.Error
                                tools   = @($_.Tools | ForEach-Object { [ordered]@{ name = $_.Name; action = $_.Action; title = $_.Title; risk = $_.Risk; description = $_.Description } })
                                skipped = @($_.Skipped | ForEach-Object { [ordered]@{ tool = $_.Tool; reason = $_.Reason } })
                            }
                        })
                }
            }
            'servers' {
                # The servers Lambek may work on, from servers.psd1, which the user writes by hand like the MCP config.
                # A starter file the user can open and fill; every server tested on reload
                $path = $script:Inventory.Path
                if ($params.ContainsKey('create') -and $params.create -eq $true -and -not (Test-Path -LiteralPath $path)) {
                    New-Item -Path (Split-Path -Path $path -Parent) -ItemType Directory -Force | Out-Null
                    Set-Content -LiteralPath $path -Value (Get-LambekInventoryStarter) -Encoding utf8NoBOM
                }
                $servers = @()
                $problem = $null
                try { $servers = @(Read-LambekInventory -Path $path) } catch { $problem = $_.Exception.Message }
                $tests = @{}
                if ($params.ContainsKey('refresh') -and $params.refresh -eq $true) {
                    $tests = Test-LambekServerList -Servers $servers
                }
                $result = [ordered]@{
                    path    = $path
                    exists  = (Test-Path -LiteralPath $path -PathType Leaf)
                    error   = $problem
                    servers = @($servers | ForEach-Object {
                            $test = $tests[$_.Name]
                            [ordered]@{
                                name = $_.Name; address = $_.Address; port = $_.Port; transport = $_.Transport; system = $_.System
                                groups = @($_.Groups); roots = @($_.Roots); protected = @($_.Protected)
                                status = $(if ($test) { $test.Status } else { $null }); message = $(if ($test) { $test.Message } else { $null })
                            }
                        })
                }
            }
            'settings' {
                # What the user may turn off, each on until then: asking Wikidata what Lambek's own slice does not hold (a
                # name or an id, never a sentence), keeping what is told in the chats, keeping the requests run
                $names = [ordered]@{ online = 'Online'; told = 'KeepTold'; requests = 'KeepRequests' }
                $result = [ordered]@{}
                foreach ($name in $names.Keys) {
                    if ($params.ContainsKey($name)) { Save-LambekSetting -Name $names[$name] -Value ([bool] $params[$name]) }
                    $result[$name] = [bool] (Get-LambekSetting -Name $names[$name] -Default $true)
                }
                # How a day is written, and how this computer writes it ("dd/MM/yyyy")
                if ($params['dates'] -in 'system', 'words', 'dmy', 'mdy', 'iso') { Save-LambekSetting -Name 'DateFormat' -Value ([string] $params.dates) }
                $result.dates = Get-LambekDayFormat
                $written = [cultureinfo]::CurrentCulture.DateTimeFormat
                $result.system = $written.ShortDatePattern.Replace('/', $written.DateSeparator)
                $result.offline = [bool] $env:LAMBEK_OFFLINE
            }
            'access' {
                # The folders of this computer the user let Lambek work in: one more given (path), one taken back
                # (revoke), or the list as it is
                if ($params.ContainsKey('path') -and $params['revoke']) { Revoke-LambekAccess -Path ([string] $params.path) -Confirm:$false }
                elseif ($params.ContainsKey('path')) { Grant-LambekAccess -Path ([string] $params.path) -Confirm:$false | Out-Null }
                $result = @(Get-LambekAccessFolder | ForEach-Object { [ordered]@{ path = $_.Path; granted = $_.Granted } })
            }
            'memory' {
                # What Lambek keeps about the user. "add" gives it something to know, "forget" takes one thing back by its
                # id, "forgetAll" everything told, "word" a word taught, "forgetRequests" the requests run, and "reset" all of it
                $kept = $null
                if ($params['add']) { $kept = Add-LambekMemoryNote -Text ([string] $params.add) }
                if ($params['forget']) {
                    $gone = @((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -ceq [string] $params.forget })
                    if ($gone.Count -gt 0) { Remove-LambekToldFact -Facts $gone }
                }
                if ($params.ContainsKey('forgetAll') -and $params.forgetAll -eq $true) { Clear-LambekTold }
                if ($params['word']) { Remove-LambekLearnedWord -Word ([string] $params.word) -Language ([string] $params['language']) }
                if ($params.ContainsKey('forgetRequests') -and $params.forgetRequests -eq $true) { Clear-LambekHistory -Confirm:$false }
                if ($params.ContainsKey('reset') -and $params.reset -eq $true) {
                    Clear-LambekTold
                    Clear-LambekHistory -Confirm:$false
                    foreach ($taught in @((Get-LambekMemoryPage).words)) { Remove-LambekLearnedWord -Word $taught.word -Language $taught.language }
                }
                $result = Get-LambekMemoryPage
                $result.kept = $kept
            }
            'userPacks' {
                # The packs the user wrote, read again when a file changed, with an example to copy (example) and the folder
                # of one that came with Lambek to improve (given). "folder" makes the folder they go in; "remove" takes one
                # away, by its file. The stamp tells the app that something changed
                if ($params.ContainsKey('folder') -and $params.folder -eq $true) { $null = New-Item -Path $script:UserPacks.Path -ItemType Directory -Force }
                if ($params['remove']) { Remove-LambekUserPack -File ([string] $params.remove) }
                Import-LambekUserPack
                $new = New-LambekUserPack
                # (the first pack that came with Lambek and has no version of the user yet)
                $given = @($script:Packs.Values | Where-Object { $_.Path -and $_.Name -notlike 'mcp-*' } | ForEach-Object { [ordered]@{ name = $_.Name; folder = Split-Path -Path $(if ($script:UserPacks.Replaced.ContainsKey($_.Name)) { $script:UserPacks.Replaced[$_.Name] } else { $_.Path }) -Parent } } |
                        Where-Object { -not $_.folder.StartsWith($script:UserPacks.Path) -and -not (Test-Path -LiteralPath (Join-Path $script:UserPacks.Path $_.name)) }) | Select-Object -First 1
                $result = [ordered]@{
                    path    = $script:UserPacks.Path
                    stamp   = $script:UserPacks.Stamp
                    packs   = @($script:UserPacks.Found | ForEach-Object { [ordered]@{ name = $_.Name; file = $_.File; same = $_.Same; error = $_.Error } })
                    example = [ordered]@{ name = $new.Name; text = $new.Text; requests = $new.Requests }
                    given   = $given
                }
            }
            'packs' {
                $result = @(Get-LambekPack | ForEach-Object {
                        [ordered]@{ name = $_.Name; version = $_.Version; description = $_.Description; actions = @($_.Actions) }
                    })
            }
            'ask' {
                if (-not $params.ContainsKey('text') -or [string]::IsNullOrWhiteSpace($params.text)) {
                    throw 'ask needs a text.'
                }
                # A pack written or changed since the last message counts from this one
                Import-LambekUserPack
                # A message about the current plan edits it, explains it, or runs it
                $kind = 'new'
                $answer = $null
                $followUp = $null
                $context = [string] $params['context']
                $selected = 0
                if ($params['step']) { $selected = [int] $params['step'] }
                # What the chat believes the user wants: it may settle a close call between two reading actions
                $chat = [string] $params['chat']
                if (-not $chat) { $chat = $context }
                if (-not $state.Contains('Beliefs')) { $state.Beliefs = @{} }
                $belief = $null
                if ($chat -and $state.Beliefs.ContainsKey($chat)) { $belief = $state.Beliefs[$chat] }
                $script:Belief = $(if ($belief) { $belief.Belief } else { $null })

                # The languages of the chat: a hidden Markov model filtered one turn at a time. The user mostly stays in a
                # language, a word of one language only is evidence for it, "ok" or a path says nothing. The most probable
                # language settles a message that could be in several (the app's own hint starts a chat it has no belief for)
                if (-not $state.Contains('Languages')) { $state.Languages = @{} }
                $words = @(Get-LambekLanguageToken -Text $params.text)
                $previous = $null
                if ($chat -and $state.Languages.ContainsKey($chat)) { $previous = $state.Languages[$chat] }
                elseif ($script:LanguageHint) { $previous = @{ $script:LanguageHint = 1.0 } }
                $languages = Get-LambekLanguageBelief -Belief $previous -Tokens $words -Text $params.text
                $script:LanguageHint = Select-LambekLanguage -Belief $languages
                if ($chat) { $state.Languages[$chat] = $languages }

                # Tu or vous, as the user last said it in this chat: "salut, tu vas bien ?" then "quelle heure est-il ?"
                # is still answered with tu
                if (-not $state.Contains('Registers')) { $state.Registers = @{} }
                $register = Get-LambekRegister -Text $params.text -Language $script:LanguageHint
                # (a word the user said, not a piece of one: "mes bot tes" says bottes, not tes)
                if ($register) {
                    $others = @(@($script:LanguageHint, 'fr', 'en') | Where-Object { $_ -in (Get-LambekAvailableLanguage) } | Select-Object -Unique)
                    $spaced = Repair-LambekSpacing -Text $params.text -Language $script:LanguageHint -Others $others -Changes ([System.Collections.Generic.List[object]]::new())
                    if ($spaced -cne $params.text) { $register = Get-LambekRegister -Text $spaced -Language $script:LanguageHint }
                }
                if ($chat -and $register) { $state.Registers[$chat] = $register }
                $script:ChatRegister = $register
                if ($chat -and $state.Registers.ContainsKey($chat)) { $script:ChatRegister = $state.Registers[$chat] }

                # What the user told in this chat: each chat has its own, kept in memory only
                if (-not $state.Contains('Told')) { $state.Told = @{} }
                if ($chat -and -not $state.Told.ContainsKey($chat)) { $state.Told[$chat] = [System.Collections.Generic.List[object]]::new() }
                # (assigned as it is: a list with nothing in it must stay the list of the chat)
                $script:Told = [System.Collections.Generic.List[object]]::new()
                if ($chat) { $script:Told = $state.Told[$chat] }

                # (what is read in Wikidata for this message only)
                $script:WorldReads = $null
                # The last question about the world answered in this chat, for one that leans on it ("il est mort quand ?")
                if (-not $state.Contains('Worlds')) { $state.Worlds = @{} }
                $script:LastWorld = $null
                if ($chat -and $state.Worlds.ContainsKey($chat)) { $script:LastWorld = $state.Worlds[$chat] }
                $script:ForgotTold = $false
                # A chat opened again after Lambek was closed: its plan is no longer in memory, so the messages that led
                # to it (said) are read again, and it is taken only when it is the same plan to the letter (its id is its hash)
                if ($context -and -not $state.Plans.Contains($context) -and $params['said']) {
                    $old = $null
                    foreach ($message in @($params.said | Where-Object { $_ } | Select-Object -Last 6)) {
                        if (-not $old) { $old = New-LambekPlan -Text ([string] $message); continue }
                        $turn = Resolve-LambekFollowUp -Plan $old -Text ([string] $message)
                        if ($turn.Plan) { $old = $(if ($turn.Kind -eq 'edit') { Copy-LambekPlanTarget -From $old -To $turn.Plan } else { $turn.Plan }) }
                    }
                    if ($old -and $old.PlanHash -ceq $context) { $state.Plans[$context] = $old }
                }
                if ($context -and $state.Plans.Contains($context)) {
                    $followUp = Resolve-LambekFollowUp -Plan $state.Plans[$context] -Text $params.text -Step $selected
                    $kind = $followUp.Kind
                    $plan = $followUp.Plan
                    # (an answer that changes the plan keeps the servers it was for)
                    if ($kind -eq 'edit' -and $plan) { $plan = Copy-LambekPlanTarget -From $state.Plans[$context] -To $plan }
                    $answer = $followUp.Answer
                }
                else {
                    # "write a python script that deletes ...": the plan of the task, and its program as the answer
                    $followUp = Resolve-LambekCodeRequest -Text $params.text
                    if ($followUp) {
                        $plan = $followUp.Plan
                        $answer = $followUp.Answer
                    }
                    else {
                        $plan = New-LambekPlan -Text $params.text
                    }
                }

                $script:Belief = $null

                # The last request of the chat that was not understood: the next one understood may be it, said another way
                if (-not $state.Contains('Failed')) { $state.Failed = @{} }
                if ($chat -and $kind -notin 'explain', 'run') {
                    if ($state.Failed.ContainsKey($chat)) { Add-LambekRephrased -Plan $plan -Previous $state.Failed[$chat] }
                    if ($plan.Status -ne 'Ready' -and -not $script:ForgotTold) { $state.Failed[$chat] = $plan } else { $state.Failed.Remove($chat) }
                }

                # The belief follows the chat: predicted from the turns before, weighed by this one (a Bayes filter)
                $rows = @($plan.Steps | Where-Object { $_.PSObject.Properties['Reading'] -and $_.Reading } | Select-Object -First 1 | ForEach-Object { $_.Reading.Rows })
                if ($chat -and $rows.Count -gt 0 -and $kind -ne 'explain') {
                    $turns = 0
                    if ($belief) { $turns = $belief.Turns + 1 }
                    $state.Beliefs[$chat] = [pscustomobject]@{ Belief = Get-LambekBelief -Belief $(if ($belief) { $belief.Belief } else { $null }) -Rows $rows -Turns $turns; Turns = $turns; Plan = $plan.PlanHash }
                }

                if ($kind -in 'explain', 'run') {
                    $result = [ordered]@{ kind = $kind; id = $context; answer = $answer }
                }
                else {
                    # Plans are kept in memory by id (at most 50)
                    $planId = $plan.PlanHash
                    if (-not $planId) { $planId = Get-LambekHash -Text "draft|$($params.text)|$context" }
                    # (a message that forgot something is not kept: it says what it forgot)
                    if (-not $script:ForgotTold) { $state.Plans[$planId] = $plan }
                    while ($state.Plans.Count -gt 50) { $state.Plans.RemoveAt(0) }

                    $result = ConvertTo-LambekHostPlan -Id $planId -Plan $plan
                    $result.kind = $kind
                    # A new or edited plan speaks through its status; only questions and small talk need words
                    if ($answer -and $plan.Status -ne 'Ready') { $result.answer = $answer }
                    if ($plan.Status -ne 'Ready' -and $kind -ne 'new') { $result.answer = ConvertTo-LambekAnswer -Plan $plan -Brief }
                    # The plan written as a program: the code is the answer
                    if ($followUp -and $followUp.PSObject.Properties['Code'] -and $followUp.Code) {
                        $result.answer = $answer
                        $result.program = $true
                    }
                    # A word just learned: say it, the plan follows
                    if ($followUp -and $followUp.PSObject.Properties['Learned']) {
                        $result.answer = @(($answer -split "`n")[0], $result['answer'] | Where-Object { $_ }) -join "`n"
                    }
                }

                # The language of the message (its frame, the chat's on a tie), so the app can keep the chat in it
                $result.language = Get-LambekLanguage -Tokens $words -Text $params.text
                # (a value alone, "Pictures" to "dans quel dossier ?", changes no language)
                if ($kind -eq 'edit' -and @($words).Count -eq 1) { $result.language = "$(@($plan.Steps | Where-Object Language | Select-Object -First 1 | ForEach-Object { $_.Language }) + @($result.language) | Select-Object -First 1)" }

                # Small talk: nothing to prove, the app shows no reading for it
                $result.talk = $false
                if ($kind -eq 'new' -and @($plan.Steps | Where-Object { $_.Action }).Count -eq 0) {
                    $result.talk = [bool](Get-LambekTalk -Text $params.text -Language $result.language)
                    # A definition or a calculation is words too, not a plan
                    if ($plan.PSObject.Properties['Reply'] -and $plan.Reply) { $result.talk = $true }
                }

                # The facts of the world read for it, as Lambek writes them in its logic ("wikidata(Q45, P36, Q597)"):
                # the same question in another language reads the same ones, whatever the words of the answer
                $result.read = @(@($script:WorldReads) | Where-Object { $_ } | Select-Object -Unique)
                # And the things they are about, named in the language of the message, for the app to show where the
                # answer comes from (each one can be looked up in Wikidata by its id). Only a thing the answer names is a
                # source of it: a fact read on the way to "I did not understand" is the source of nothing said
                $said = [string] $result['answer']
                $base = $(if ($result.read.Count -gt 0 -and $said) { Get-LambekFactBase })
                $result.sources = @(if ($base) {
                        foreach ($known in @($result.read | ForEach-Object { [regex]::Matches($_, '\bQ\d+\b') | ForEach-Object Value } | Select-Object -Unique)) {
                            $thing = $base.Thing($known)
                            if ($thing) {
                                $label = $thing.Label($result.language)
                                if ($label -and $said.IndexOf($label, [StringComparison]::OrdinalIgnoreCase) -ge 0) { [ordered]@{ id = $known; label = $label } }
                            }
                        }
                    })
                # Kept while the chat stays on it: the things of the answer first, then those of the question. An order, or
                # something told, ends it
                if ($chat) {
                    $ids = @($result.read | ForEach-Object { [regex]::Matches($_, '\bQ\d+\b') | ForEach-Object Value } | Select-Object -Unique)
                    if ($ids.Count -gt 0 -and $said -and $result.talk -and $base) {
                        $question = $(if ($script:LastWorld -and $state.Worlds.ContainsKey($chat) -and $script:LastWorld.PSObject.Properties['Leaned'] -and $script:LastWorld.Leaned) { $script:LastWorld.Text } else { [string] $params.text })
                        $asked = " $([LambekFacts]::Plain($question)) "
                        $inQuestion = @($ids | Where-Object { $known = $base.Thing($_); $known -and $asked.Contains(" $([LambekFacts]::Plain($known.Label($result.language))) ") })
                        $state.Worlds[$chat] = [pscustomobject]@{ Text = $question; Language = $result.language; Ids = @(@($ids | Where-Object { $_ -notin $inQuestion }) + $inQuestion); Leaned = $false }
                    }
                    elseif (@($plan.Steps | Where-Object { $_.Action -or ($_.PSObject.Properties['Statement'] -and $_.Statement) }).Count -gt 0) { $state.Worlds.Remove($chat) }
                }
                $script:LastWorld = $null
                # (a message that forgot something leaves not even its own reading kept, Clear-LambekForgottenTrace)
                if ($script:ForgotTold) { Clear-LambekReadCache }
            }
            'edit' {
                $plan = Get-LambekHostPlan -State $state -Params $params
                foreach ($key in 'step', 'name') {
                    if (-not $params.ContainsKey($key)) { throw "edit needs $key." }
                }
                $value = $null
                if ($params.ContainsKey('value')) { $value = [string] $params.value }

                # (an answer for one server alone changes that server's value, or leaves it out when there is none)
                if ($params.ContainsKey('server') -and $params.server) {
                    $edited = Set-LambekServerParameter -Plan $plan -Server ([string] $params.server) -Step ([int] $params.step) -Name $params.name -Value $value
                }
                else {
                    $edited = Set-LambekPlanParameter -Plan $plan -Step ([int] $params.step) -Name $params.name -Value $value
                }
                $planId = $edited.PlanHash
                if (-not $planId) { $planId = Get-LambekHash -Text "draft|$($params.id)|$($params.step)|$($params.name)|$value" }
                $state.Plans[$planId] = $edited
                while ($state.Plans.Count -gt 50) { $state.Plans.RemoveAt(0) }

                $result = ConvertTo-LambekHostPlan -Id $planId -Plan $edited
            }
            'simulate' {
                $plan = Get-LambekHostPlan -State $state -Params $params
                $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $AuditPath
                $state.Simulations[$params.id] = $simulation
                $confirm = Get-LambekConfirmLabel -Plan $plan -Simulation $simulation -Language ([string] $params['language'])

                $result = [ordered]@{
                    id               = $params.id
                    status           = $simulation.Status
                    risk             = $simulation.Risk
                    asks             = $simulation.Asks
                    confirmationCode = $simulation.ConfirmationCode
                    # How the app asks: what a yes would do, in the words of its window ("Supprimer 3 fichiers"),
                    # whether it can be brought back (all of it goes to the trash), whether it is for good
                    final            = [bool] $simulation.Final
                    recoverable      = Test-LambekRecoverable -Plan $plan -Simulation $simulation
                    confirm          = $(if ($confirm) { $confirm.Label })
                    confirmVerb      = $(if ($confirm) { $confirm.Verb })
                    answer           = ConvertTo-LambekAnswer -Plan $plan -Simulation $simulation -Brief
                    steps            = @($simulation.Steps | ForEach-Object {
                            [ordered]@{ step = $_.Step; action = $_.Action; status = $_.Status; count = $_.Count; affected = @($_.Affected | Select-Object -First 50); message = $_.Message }
                        })
                    servers          = @(if ($simulation.PSObject.Properties['Servers']) { ConvertTo-LambekHostServer -Servers $simulation.Servers -Language (Get-LambekPlanLanguage -Plan $plan) })
                    # (the folders it would need and has no access to yet: the app asks for them)
                    access           = @(if ($simulation.PSObject.Properties['Access']) { $simulation.Access })
                }
            }
            'approve' {
                $plan = Get-LambekHostPlan -State $state -Params $params
                if (-not $state.Simulations.ContainsKey($params.id)) {
                    throw 'Simulate the plan before approving it.'
                }
                $confirmation = ''
                if ($params.ContainsKey('confirmation')) { $confirmation = [string] $params.confirmation }

                $approval = Approve-LambekPlan -Simulation $state.Simulations[$params.id] -Confirmation $confirmation -AuditPath $AuditPath
                $state.Approvals[$params.id] = $approval
                $result = [ordered]@{ id = $params.id; approved = $true; expiresAt = $approval.ExpiresAt.ToString('o') }
            }
            'run' {
                $plan = Get-LambekHostPlan -State $state -Params $params
                $approval = $null
                if ($state.Approvals.ContainsKey($params.id)) { $approval = $state.Approvals[$params.id] }

                $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $AuditPath
                # A plan the user ran is a confirmation: the belief of its chat is sure again (no drift since)
                if ($execution.Status -eq 'Completed' -and $state.Contains('Beliefs')) {
                    foreach ($entry in $state.Beliefs.Values) { if ($entry.Plan -eq $plan.PlanHash) { $entry.Turns = 0 } }
                }
                $result = [ordered]@{
                    id     = $params.id
                    status = $execution.Status
                    reason = $execution.Reason
                    answer = ConvertTo-LambekAnswer -Plan $plan -Execution $execution -Brief
                    steps  = @($execution.Steps | ForEach-Object {
                            [ordered]@{
                                step   = $_.Step
                                action = $_.Action
                                status = $_.Status
                                error  = $_.Error
                                output = @($_.Output | Select-Object -First 100 | ForEach-Object { ConvertTo-LambekHostValue -Value $_ })
                                # (how many there are, when only the first ones are sent)
                                total  = [Math]::Max([int] $_.Count, @($_.Output).Count)
                            }
                        })
                    servers = @(if ($execution.PSObject.Properties['Servers']) { ConvertTo-LambekHostServer -Servers $execution.Servers -Language (Get-LambekPlanLanguage -Plan $plan) })
                    access  = @(if ($execution.PSObject.Properties['Access']) { $execution.Access })
                }
            }
            'audit' {
                $limit = 50
                if ($params.ContainsKey('limit')) { $limit = [int] $params.limit }
                $entries = @()
                $valid = $true
                if (Test-Path -LiteralPath $AuditPath) {
                    $entries = @(Get-Content -LiteralPath $AuditPath -Tail $limit | ForEach-Object { $_ | ConvertFrom-Json -AsHashtable })
                    $valid = (Test-LambekAudit -Path $AuditPath).IsValid
                }
                $result = [ordered]@{ valid = $valid; entries = $entries }
            }
            'react' {
                # A reaction to an answer (an emoji): read as its words, never as an order, never learned from
                if (-not $params.ContainsKey('emoji') -or [string]::IsNullOrWhiteSpace($params.emoji)) { throw 'react needs an emoji.' }
                $language = 'en'
                if ($params['language'] -and "$($params.language)" -ne 'auto') { $language = [string] $params.language }
                if ($language -notin @(Get-LambekAvailableLanguage)) { $language = 'en' }
                $read = Get-LambekReaction -Emoji ([string] $params.emoji) -Language $language
                $result = [ordered]@{ act = $read.Act; answer = $read.Answer; words = $read.Words; language = $language }
            }
            'emojis' {
                # The emoji to react with, by group, each with its name and keywords in the language (to search them)
                $language = 'en'
                if ($params['language'] -and "$($params.language)" -in @(Get-LambekAvailableLanguage)) { $language = [string] $params.language }
                $table = Get-LambekEmojiTable -Language $language
                if ($table.Count -le 1) { $language = 'en'; $table = Get-LambekEmojiTable -Language $language }
                $names = $table['#groups']
                $byGroup = [System.Collections.Generic.SortedDictionary[int, System.Collections.Generic.List[object]]]::new()
                foreach ($entry in $table.Values) {
                    # (the skin tones are a group of their own: no reaction)
                    if ($entry -isnot [pscustomobject] -or $entry.Group -eq 2) { continue }
                    if (-not $byGroup.ContainsKey($entry.Group)) { $byGroup[$entry.Group] = [System.Collections.Generic.List[object]]::new() }
                    $byGroup[$entry.Group].Add([ordered]@{ emoji = $entry.Emoji; label = $entry.Label; tags = @($entry.Tags) })
                }
                $result = [ordered]@{
                    language = $language
                    groups   = @(foreach ($group in $byGroup.Keys) { [ordered]@{ name = $(if ($names.ContainsKey($group)) { $names[$group] } else { '' }); emojis = $byGroup[$group].ToArray() } })
                }
            }
            'inspect' {
                # Files sent without a message: what Lambek can read from them
                $paths = @($params['paths'] | Where-Object { $_ } | ForEach-Object { [string] $_ })
                if ($paths.Count -eq 0) { throw 'inspect needs paths.' }
                $language = 'en'
                if ($script:LanguageHint) { $language = $script:LanguageHint }
                $result = [ordered]@{ kind = 'files'; language = $language; answer = (Get-LambekFileReport -Path $paths -Language $language) }
            }
            default {
                throw "Unknown method '$($request.method)'."
            }
        }

        $response = [ordered]@{ id = $id; result = $result }
    }
    catch {
        $response = [ordered]@{ id = $id; error = [ordered]@{ message = $_.Exception.Message } }
    }
    finally {
        $script:LanguageHint = $null
        $script:Incognito = $false
    }

    return ($response | ConvertTo-Json -Depth 12 -Compress)
}
