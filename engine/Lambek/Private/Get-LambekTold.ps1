function Get-LambekTold {
    # What the user told in this conversation, oldest first. The app gives each chat its own list;
    # without it, the session is the conversation. Nothing here is written to disk
    if ($null -eq $script:Told) { $script:Told = [System.Collections.Generic.List[object]]::new() }
    return , $script:Told
}

function Get-LambekBoard {
    # The blackboard where everything Lambek holds is put, with what it is and where it comes from
    if ($null -eq $script:Board) { $script:Board = [LambekBoard]::new() }
    return $script:Board
}

function Add-LambekBoardFact {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Fact,

        [string] $Status = 'told',

        [string] $Source = 'user'
    )

    # A thing told, put on the board: what it says (its key, the same whatever the order of its parts), its sign,
    # what it is the reason of, the way it was written, the day it was told
    $core = $null
    if ($Fact.PSObject.Properties['Core'] -and $Fact.Core) { $core = "$($Fact.Core)" }
    $reasonFor = $null
    if ($Fact.PSObject.Properties['ReasonFor'] -and $Fact.ReasonFor) { $reasonFor = "$($Fact.ReasonFor)" }
    $negated = [bool] ($Fact.PSObject.Properties['Negated'] -and $Fact.Negated)
    $day = $null
    if ($Fact.PSObject.Properties['Told'] -and $Fact.Told) { $day = "$($Fact.Told)" }
    return (Get-LambekBoard).Put($Fact, $Status, $Source, $day, $core, $negated, $reasonFor, "$($Fact.Form)", [int[]] @())
}

function Add-LambekTold {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    # The meanings read in the plan are kept, once each, and the oldest go when there are too many.
    # Each one is also written in the journal, with the day and the words it was told in
    $told = Get-LambekTold
    foreach ($step in @($Plan.Steps)) {
        if ($step.PSObject.Properties['Asked'] -and $step.Asked -and $step.Asked.PSObject.Properties['Forget'] -and $step.Asked.Forget) { Clear-LambekTold; return }
        if (-not $step.PSObject.Properties['Statement'] -or -not $step.Statement) { continue }
        # Said again: it is the most recent thing said once more (who "she" is depends on it), and written once
        $again = @($told | Where-Object { $_.Form -ceq $step.Statement.Form })
        if ($again.Count -gt 0) { [void] $told.Remove($again[0]); $told.Add($again[0]); continue }
        # Told in the place of what was told ("non, ma soeur habite a Paris"): what it takes back no longer counts, and
        # the journal says so
        if ($step.Statement.PSObject.Properties['Correcting'] -and $step.Statement.Correcting) {
            $all = @($told.ToArray()) + @((Get-LambekToldJournal).ToArray())
            $old = Find-LambekToldCorrected -Fact $step.Statement -Facts $all
            if ($old) {
                # (a thing of this conversation is in the journal too, as another line: both are taken back)
                foreach ($same in @($all | Where-Object { $_ -and "$($_.Core)" -ceq "$($old.Core)" -and -not ($_.PSObject.Properties['Replaced'] -and $_.Replaced) })) { Set-LambekToldReplaced -Fact $same -By $step.Statement }
                $step.Statement | Add-Member -NotePropertyName Replacing -NotePropertyValue $old -Force
            }
        }
        $told.Add($step.Statement)
        Write-LambekToldJournal -Fact $step.Statement
        [void] (Add-LambekBoardFact -Fact $step.Statement -Status 'told' -Source 'user')
    }
    while ($told.Count -gt 50) { $told.RemoveAt(0) }
}

function Get-LambekNow {
    # The time it is: tests set it, so that "yesterday" is the same day at every run
    if ($script:Now) { return [datetime] $script:Now }
    return [datetime]::Now
}

function Get-LambekSaidDay {
    param([pscustomobject] $Request)

    # The day, week, month or year the words of time point at, counted from today:
    # "yesterday" told on Tuesday and "yesterday" asked on Friday are not the same day
    $dialogue = (Get-LambekLexicon -Language $Request.Language).Dialogue
    if (-not $dialogue -or -not $dialogue['Times']) { return $null }
    $text = " $(@($Request.Tokens) -join ' ') "
    foreach ($phrase in @($dialogue['Times'].Keys) | Sort-Object { -$_.Length }, { $_ }) {
        if (-not $text.Contains(" $phrase ")) { continue }
        $unit, $offset = "$($dialogue['Times'][$phrase])" -split ':'
        $today = (Get-LambekNow).Date
        $invariant = [cultureinfo]::InvariantCulture
        switch ($unit) {
            'day' { return $today.AddDays([int] $offset).ToString('yyyy-MM-dd', $invariant) }
            'week' {
                $day = $today.AddDays(7 * [int] $offset)
                return '{0:0000}-W{1:00}' -f [System.Globalization.ISOWeek]::GetYear($day), [System.Globalization.ISOWeek]::GetWeekOfYear($day)
            }
            'month' { return $today.AddMonths([int] $offset).ToString('yyyy-MM', $invariant) }
            'year' { return $today.AddYears([int] $offset).ToString('yyyy', $invariant) }
        }
        return $null
    }
    return $null
}

function Write-LambekToldJournal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Fact
    )

    # One line per thing told, never changed afterwards: each line carries the hash of the line before,
    # so a line added, removed or edited by hand is seen when the journal is read. Nothing is written in an incognito chat
    $now = Get-LambekNow
    $Fact.Told = $now.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    if ($script:Incognito) { return }
    $folder = Split-Path -Path $script:ToldPath -Parent
    if ($folder -and -not (Test-Path -LiteralPath $folder)) { New-Item -Path $folder -ItemType Directory -Force | Out-Null }
    # The line follows the last one that can be trusted
    $journal = Get-LambekToldJournal
    $previousHash = ''
    if ($journal.Count -gt 0) { $previousHash = $journal[$journal.Count - 1].Hash }
    $lexicon = Get-LambekLexicon -Language $Fact.Language
    $values = [ordered]@{}
    foreach ($name in $Fact.Parameters.Keys) { $values[$name] = Format-LambekValue -Value $Fact.Parameters[$name] }
    $entry = [ordered]@{
        Told         = $Fact.Told
        Text         = $Fact.Text
        Said         = $(if ($Fact.PSObject.Properties['Said']) { $Fact.Said } else { $null })
        Negated      = $(if ($Fact.PSObject.Properties['Negated']) { [bool] $Fact.Negated } else { $false })
        Core         = $(if ($Fact.PSObject.Properties['Core']) { $Fact.Core } else { $Fact.Form })
        ReasonFor    = $(if ($Fact.PSObject.Properties['ReasonFor']) { $Fact.ReasonFor } else { $null })
        Language     = $Fact.Language
        Form         = $Fact.Form
        Action       = $Fact.Action
        Values       = $values
        What         = $(if ($Fact.PSObject.Properties['What'] -and $Fact.What) { $Fact.What } else { Get-LambekStepSentence -Step ([pscustomobject]@{ Action = $Fact.Action; Parameters = $Fact.Parameters; Output = $null }) -Language $Fact.Language -Units $lexicon.Answer.Units -Unchecked })
        Agent        = $Fact.Agent
        Name         = $Fact.Name
        Wish         = $Fact.Wish
        Time         = $Fact.Time
        Day          = $Fact.Day
        Status       = 'told'
        Source       = 'user'
        PreviousHash = $previousHash
    }
    # Naskh: a thing told that cannot be true with an older one replaces it. The journal is never changed, so the new
    # line names the hash of the line it replaces, and the old line stays where it was, with the day it was told
    if ($Fact.PSObject.Properties['Replaces'] -and $Fact.Replaces) {
        $entry.Status = 'replaces'
        $entry.Replaces = "$($Fact.Replaces)"
    }
    # A rule: its condition is kept with it, in the same shape as a thing told
    if ($Fact.PSObject.Properties['Condition'] -and $Fact.Condition) {
        $if = $Fact.Condition
        $ifValues = [ordered]@{}
        if ($if.PSObject.Properties['Values']) { foreach ($name in @($if.Values.Keys)) { $ifValues[$name] = "$($if.Values[$name])" } }
        else { foreach ($name in @($if.Parameters.Keys)) { $ifValues[$name] = Format-LambekValue -Value $if.Parameters[$name] } }
        $entry.Condition = [ordered]@{
            Text     = $if.Text
            Said     = $(if ($if.PSObject.Properties['Said']) { $if.Said } else { $null })
            Negated  = [bool] ($if.PSObject.Properties['Negated'] -and $if.Negated)
            Core     = $(if ($if.PSObject.Properties['Core']) { $if.Core } else { $null })
            Language = $if.Language
            Form     = $if.Form
            Action   = $if.Action
            Values   = $ifValues
            Agent    = $if.Agent
            Name     = $if.Name
            Time     = $if.Time
            Day      = $if.Day
        }
        $entry.Then = $Fact.Then
        $entry.ThenForm = $Fact.ThenForm
    }
    # One of several told in one sentence ("Minou, Tom et Felix sont mes chats"): that sentence, to be said back whole
    if ($Fact.PSObject.Properties['Joined'] -and $Fact.Joined) { $entry.Joined = "$($Fact.Joined)" }
    $entry.Hash = Get-LambekHash -Text ($entry | ConvertTo-Json -Compress -Depth 4)
    $Fact.Hash = $entry.Hash
    Add-Content -LiteralPath $script:ToldPath -Value ($entry | ConvertTo-Json -Compress -Depth 4) -Encoding utf8
    $line = [pscustomobject] $entry
    if ($entry.Contains('Condition')) { $line.Condition = [pscustomobject] $entry.Condition }
    $journal.Add($line)
    [void] (Add-LambekBoardFact -Fact $line -Status 'told' -Source 'journal')
}

function Get-LambekToldJournal {
    # What was told in every conversation, oldest first, read once. A line whose hash is not the one of its content,
    # or that does not follow the last line trusted, was changed by hand: it is left out, and the answer says so
    if ($null -ne $script:ToldJournal) { return , $script:ToldJournal }
    $script:ToldJournal = [System.Collections.Generic.List[object]]::new()
    $script:ToldDoubt = 0
    # What the board held from the journal is read again with it
    (Get-LambekBoard).Drop('journal')
    if (-not (Test-Path -LiteralPath $script:ToldPath -PathType Leaf)) { return , $script:ToldJournal }
    $previousHash = ''
    foreach ($line in Get-Content -LiteralPath $script:ToldPath -Encoding utf8) {
        if (-not $line.Trim()) { continue }
        try { $entry = $line | ConvertFrom-Json -AsHashtable } catch { $script:ToldDoubt++; continue }
        $hash = "$($entry['Hash'])"
        $entry.Remove('Hash')
        if ("$($entry['PreviousHash'])" -ne $previousHash -or (Get-LambekHash -Text ($entry | ConvertTo-Json -Compress -Depth 4)) -ne $hash) {
            $script:ToldDoubt++
            continue
        }
        $entry.Hash = $hash
        $previousHash = $hash
        $fact = [pscustomobject] $entry
        # (a rule keeps its condition as a thing of its own)
        if ($entry.Contains('Condition') -and $entry['Condition']) { $fact.Condition = [pscustomobject] $entry['Condition'] }
        $script:ToldJournal.Add($fact)
        # (a line written before the board has no status: it was told)
        $status = 'told'
        if ($entry.Contains('Status') -and $entry['Status']) { $status = "$($entry['Status'])" }
        # (a line that replaces another is a thing told like any other: what it replaces is said by its own field)
        if ($status -eq 'replaces') { $status = 'told' }
        [void] (Add-LambekBoardFact -Fact $fact -Status $status -Source 'journal')
    }
    # A line a later line replaces is left where it is and no longer counts (Set-LambekToldReplaced)
    $replaced = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($fact in $script:ToldJournal) {
        if ($fact.PSObject.Properties['Replaces'] -and $fact.Replaces) { [void] $replaced.Add("$($fact.Replaces)") }
    }
    foreach ($fact in $script:ToldJournal) {
        if ($replaced.Contains("$($fact.Hash)")) { $fact | Add-Member -NotePropertyName Replaced -NotePropertyValue $true -Force }
    }
    return , $script:ToldJournal
}

function Set-LambekToldReplaced {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Changes an object in memory only.')]
    [CmdletBinding()]
    param(
        # The older thing told, which no longer counts
        [Parameter(Mandatory)]
        [pscustomobject] $Fact,

        # The thing told now, whose line in the journal will name it
        [Parameter(Mandatory)]
        [pscustomobject] $By
    )

    $Fact | Add-Member -NotePropertyName Replaced -NotePropertyValue $true -Force
    $hash = $(if ($Fact.PSObject.Properties['Hash']) { "$($Fact.Hash)" } else { '' })
    if ($hash) { $By | Add-Member -NotePropertyName Replaces -NotePropertyValue $hash -Force }
    $told = Get-LambekTold
    $at = $told.IndexOf($Fact)
    if ($at -ge 0) { [void] $told.RemoveAt($at) }
    # (the same thing told has a line of its own in the journal, read as another thing: it is marked there too)
    if ($hash) {
        foreach ($line in (Get-LambekToldJournal)) {
            if ("$($line.Hash)" -eq $hash) { $line | Add-Member -NotePropertyName Replaced -NotePropertyValue $true -Force }
        }
    }
}

function Get-LambekTakenBackText {
    param([string] $Text, [string] $Language)

    # What follows the words that take back what was told, when the sentence opens with them ("non, ma soeur habite a
    # Paris", "actually, my sister lives in Paris"): the words of each language for it, marked off by a comma or a colon,
    # or those it says where English says "actually" (Get-LambekCategoryVocabulary). Nothing when it does not open so
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    if (-not $data) { return $null }
    $escape = { param($words) @($words | Where-Object { $_ } | Sort-Object { -"$_".Length }, { "$_" } | ForEach-Object { [regex]::Escape("$_") -replace '\\ ', '\s+' }) }
    $taking = @(& $escape $data['Corrections'])
    $opening = @(& $escape $data['Actually'])
    $plain = "$Text".Trim()
    $taken = $null
    if ($taking.Count -gt 0) {
        $match = [regex]::Match($plain, "(?i)^(?:(?:$($taking -join '|'))\s*[,:]\s*)+(?:(?:$($taking -join '|'))\s+)?")
        if ($match.Success -and $match.Length -lt $plain.Length) { $taken = $plain.Substring($match.Length) }
    }
    if (-not $taken -and $opening.Count -gt 0) {
        $match = [regex]::Match($plain, "(?i)^(?:$($opening -join '|'))(?:\s*[,:]\s*|\s+)")
        if ($match.Success -and $match.Length -lt $plain.Length) { $taken = $plain.Substring($match.Length) }
    }
    if (-not $taken) { return $null }
    return $taken.Substring(0, 1).ToUpperInvariant() + $taken.Substring(1)
}

function Find-LambekToldCorrected {
    param([pscustomobject] $Fact, [object[]] $Facts)

    # What a thing told in the place of what was told takes back: the last thing told before with the same verb, of the
    # same one, with the same kinds of complements ("habite a Lyon" for "habite a Paris"), saying something else
    if (-not "$($Fact.Action)".StartsWith('verb:') -or -not $Fact.PSObject.Properties['Parameters'] -or -not $Fact.Parameters) { return $null }
    $keys = (@($Fact.Parameters.Keys | ForEach-Object { "$_" } | Sort-Object) -join '|')
    if (-not $keys) { return $null }
    $older = @($Facts | Where-Object {
            $_ -and -not [object]::ReferenceEquals($_, $Fact) -and -not ($_.PSObject.Properties['Replaced'] -and $_.Replaced) -and
            "$($_.Action)" -eq "$($Fact.Action)" -and "$($_.Agent)" -eq "$($Fact.Agent)" -and "$($_.Name)" -eq "$($Fact.Name)" -and
            $_.PSObject.Properties['Parameters'] -and $_.Parameters -and (@($_.Parameters.Keys | ForEach-Object { "$_" } | Sort-Object) -join '|') -eq $keys -and
            "$($_.Core)" -cne "$($Fact.Core)"
        })
    if ($older.Count -eq 0) { return $null }
    return $older[-1]
}

function Remove-LambekToldFact {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The user asked for it in words: "forget that Rex is a dog".')]
    [CmdletBinding()]
    param(
        # The things told to forget, of this conversation or of the journal
        [Parameter(Mandatory)]
        [object[]] $Facts
    )

    # "forget that Rex is a dog": that thing told goes, from the conversation, the board and the journal, as if it had
    # never been told. Forgetting is the one thing that changes the journal: the line goes, and the lines after it are
    # chained again, each with the hash of the line now before it. What it had replaced, taken back already, goes with
    # it, so that nothing taken back counts again. It cannot be undone
    $hashes = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($fact in $Facts) {
        if ($fact.PSObject.Properties['Hash'] -and $fact.Hash) { [void] $hashes.Add("$($fact.Hash)") }
        if ($fact.PSObject.Properties['Replaces'] -and $fact.Replaces) { [void] $hashes.Add("$($fact.Replaces)") }
    }
    $told = Get-LambekTold
    $board = Get-LambekBoard
    for ($i = $told.Count - 1; $i -ge 0; $i--) {
        $one = $told[$i]
        $hash = $(if ($one.PSObject.Properties['Hash'] -and $one.Hash) { "$($one.Hash)" } else { '' })
        if (@($Facts | Where-Object { [object]::ReferenceEquals($_, $one) }).Count -gt 0 -or ($hash -and $hashes.Contains($hash))) {
            [void] $board.Take($one)
            $told.RemoveAt($i)
        }
    }
    Clear-LambekForgottenTrace -Facts $Facts -Hashes $hashes
    if ($hashes.Count -eq 0 -or -not (Test-Path -LiteralPath $script:ToldPath -PathType Leaf)) { return }
    # (each line kept is chained again; what names a line by its hash names it by its new one)
    # (a line that was not trusted, changed by hand, is left as it is, and stays untrusted: it is never chained)
    $renamed = @{}
    $previousHash = ''
    $trusted = ''
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($line in Get-Content -LiteralPath $script:ToldPath -Encoding utf8) {
        if (-not $line.Trim()) { continue }
        try { $entry = $line | ConvertFrom-Json -AsHashtable } catch { $lines.Add($line); continue }
        $hash = "$($entry['Hash'])"
        $entry.Remove('Hash')
        if ("$($entry['PreviousHash'])" -ne $trusted -or (Get-LambekHash -Text ($entry | ConvertTo-Json -Compress -Depth 4)) -ne $hash) { $lines.Add($line); continue }
        $trusted = $hash
        if ($hashes.Contains($hash)) { continue }
        $entry['PreviousHash'] = $previousHash
        if ($entry.Contains('Replaces') -and $entry['Replaces'] -and $renamed.ContainsKey("$($entry['Replaces'])")) { $entry['Replaces'] = $renamed["$($entry['Replaces'])"] }
        $new = Get-LambekHash -Text ($entry | ConvertTo-Json -Compress -Depth 4)
        $renamed[$hash] = $new
        $entry.Hash = $new
        $previousHash = $new
        $lines.Add(($entry | ConvertTo-Json -Compress -Depth 4))
    }
    Set-Content -LiteralPath $script:ToldPath -Value $lines.ToArray() -Encoding utf8
    # (the things of this conversation carry the hash of their line: the new one)
    foreach ($one in $told) {
        if ($one.PSObject.Properties['Hash'] -and $one.Hash -and $renamed.ContainsKey("$($one.Hash)")) { $one.Hash = $renamed["$($one.Hash)"] }
        if ($one.PSObject.Properties['Replaces'] -and $one.Replaces -and $renamed.ContainsKey("$($one.Replaces)")) { $one.Replaces = $renamed["$($one.Replaces)"] }
    }
    # (the journal is read again from the disk, with what the board held from it)
    $script:ToldJournal = $null
}

function Clear-LambekForgottenTrace {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The user asked for it in words: "forget that Rex is a dog".')]
    param([object[]] $Facts, [System.Collections.Generic.HashSet[string]] $Hashes)

    # What is forgotten leaves no trace in memory either (the test of the canary: a name never seen, told, used,
    # forgotten, then looked for everywhere): not in what the other chats of the app were told, where the same line of
    # the journal was read; not in the readings kept to go faster, keyed by the words said; not in the plans the app
    # keeps, the message not understood kept for the next one, or the question waiting for its answer, which may say
    # it or what was concluded from it. A plan kept is dropped whole: what it rests on cannot be told apart
    if ($script:HostState -and $script:HostState.Contains('Told')) {
        foreach ($list in @($script:HostState['Told'].Values)) {
            for ($i = $list.Count - 1; $i -ge 0; $i--) {
                $one = $list[$i]
                $hash = $(if ($one.PSObject.Properties['Hash'] -and $one.Hash) { "$($one.Hash)" } else { '' })
                if (@($Facts | Where-Object { [object]::ReferenceEquals($_, $one) }).Count -gt 0 -or ($hash -and $Hashes.Contains($hash))) { $list.RemoveAt($i) }
            }
        }
    }
    # (what the other chats concluded, and the proof of their last answer, may rest on it: they go, and are worked out
    # again from what is still told when asked; this chat keeps its own, to say what fell with it)
    $here = Get-LambekTold
    foreach ($kept in @($script:Derivations, $script:LastProofs)) {
        if ($null -eq $kept) { continue }
        foreach ($chat in @($kept.Keys)) { if (-not [object]::ReferenceEquals($chat, $here)) { [void] $kept.Remove($chat) } }
    }
    $script:ReadCache.Clear()
    $script:CategoryReadings = $null
    $script:SpeechReadings = $null
    $script:CategoryPending = $null
    if ($script:HostState) {
        $script:HostState.Plans.Clear()
        if ($script:HostState.Contains('Failed')) { $script:HostState['Failed'].Clear() }
    }
    $script:ForgotTold = $true
}

function Clear-LambekTold {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The user asked for it in words: "forget what I told you".')]
    [CmdletBinding()]
    param()

    # "forget what I told you": the conversation and the journal are emptied. It cannot be undone
    (Get-LambekTold).Clear()
    (Get-LambekBoard).Clear()
    $script:LastProofs = $null
    $script:Derivations = $null
    $script:ProblemStores = $null
    $script:CategoryPending = $null
    $script:ToldJournal = [System.Collections.Generic.List[object]]::new()
    $script:ToldDoubt = 0
    if (Test-Path -LiteralPath $script:ToldPath -PathType Leaf) { Remove-Item -LiteralPath $script:ToldPath -Force }
    # (nor is anything of it left in memory: what the other chats were told goes with the journal, Clear-LambekForgottenTrace)
    if ($script:HostState -and $script:HostState.Contains('Told')) { foreach ($list in @($script:HostState['Told'].Values)) { $list.Clear() } }
    Clear-LambekForgottenTrace -Facts @() -Hashes ([System.Collections.Generic.HashSet[string]]::new())
}

function Format-LambekFact {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Fact,

        [Parameter(Mandatory)]
        [string] $Language,

        [string] $Register = 'vous',

        # In a list that already says it was told ("parce que vous m'avez dit :", "deduit avec :"): what cannot be said
        # back is only quoted, "...", not "vous m'avez dit : ..." again
        [switch] $Bare,

        # In a line that already says the day it was told ("Dit le 2026-10-06. ..."): not said again
        [switch] $Undated
    )

    # One thing told, said back. First as a sentence, the user's own turned to the other side ("you bought a car"),
    # kept only when reading it again gives the same thing told; otherwise in the user's own words, quoted:
    # what Lambek cannot say right is never said in a form ("Who: ... What: ..."), nor guessed
    $lexicon = Get-LambekLexicon -Language $Language
    $say = $lexicon.Dialogue.Say
    # How many there are of a thing ("il y a 3 chats"): said back as it was said; nobody is in it to be turned to the
    # other side ("ci sono 3 gatti" is never "vi sono")
    if ("$($Fact.Action)" -eq 'verb:exist') {
        $said = "$($Fact.Text)".Trim().TrimEnd('.', '!', ';').Trim()
        return "$($said.Substring(0, 1).ToUpperInvariant())$($said.Substring(1))."
    }
    # One of several told in one sentence ("Rex et Max sont des chiens"): that sentence, as it was said, from the
    # other side
    if ($Fact.PSObject.Properties['Joined'] -and $Fact.Joined) {
        $whole = ConvertTo-LambekOtherSide -Text ("$($Fact.Joined)".Trim() -replace '[.!;]+$', '') -Language $Language -Register $Register
        if ($whole) {
            # (written the way each of them alone is: with a capital and a period, or without)
            $alone = $Fact.PSObject.Copy()
            $alone.PSObject.Properties.Remove('Joined')
            $plain = "$(Format-LambekFact -Fact $alone -Language $Language -Register $Register -Bare:$Bare -Undated:$Undated)".Trim()
            $whole = $whole.Trim().TrimEnd('.')
            # (or, when each alone is only quoted, as a sentence of its own)
            $sentence = $plain -match '^\p{L}'
            if (-not $sentence -or $plain -cmatch '^\p{Lu}') { $whole = $whole.Substring(0, 1).ToUpperInvariant() + $whole.Substring(1) }
            if (-not $sentence -or $plain.EndsWith('.')) { $whole += '.' }
            return $whole
        }
    }
    # A rule told ("s'il pleut, je prends le bus"): the condition and what holds then, each said back and read again,
    # in the language it was told in, as everything told is ("if it rains" is never "si it rains")
    if ($Fact.PSObject.Properties['Condition'] -and $Fact.Condition -and $say['IfThen']) {
        $told = $Language
        if ($Fact.PSObject.Properties['Language'] -and $Fact.Language -and $Fact.Language -ne $Language) {
            $own = Get-LambekLexicon -Language "$($Fact.Language)"
            if ($own.Dialogue -and $own.Dialogue.Say['IfThen']) { $told = "$($Fact.Language)"; $lexicon = $own }
        }
        $if = Get-LambekFactSentence -Fact $Fact.Condition -Register $Register
        $then = Get-LambekFactSentence -Fact $Fact -Register $Register
        if ($if -and $then) {
            $sentence = $lexicon.Dialogue.Say['IfThen'] -f (Format-LambekInline -Text $if -Language $told), (Format-LambekInline -Text $then -Language $told)
            $general = $lexicon.Dialogue['General']
            if ($general -and $general['Elide']) { foreach ($pair in $general['Elide'].GetEnumerator()) { $sentence = [regex]::Replace($sentence, "(?<!\p{L})$([regex]::Escape($pair.Key))(?!\p{L})", $pair.Value) } }
            $sentence = $sentence.Substring(0, 1).ToUpperInvariant() + $sentence.Substring(1)
            return "$sentence."
        }
        return $say[$(if ($Bare -and $say['Quote']) { 'Quote' } else { 'Quoted' })] -f ($say['IfThen'] -f "$($Fact.Condition.Text)".Trim(), "$($Fact.Text)".Trim())
    }
    if ($Fact.PSObject.Properties['Text'] -and $Fact.Text -and $Fact.Language) {
        $sentence = Get-LambekFactSentence -Fact $Fact -Register $Register
        if ($sentence) {
            # "yesterday" told another day is said with the day it was
            if ($Fact.PSObject.Properties['PreviousHash'] -and $Fact.Time -and $Fact.Day) { $sentence += " ($($Fact.Day))" }
            if ($Undated) { return $sentence }
            return (Add-LambekFactAge -Sentence $sentence -Fact $Fact -Language $Language)
        }
        $quoted = $say[$(if ($Bare -and $say['Quote']) { 'Quote' } else { 'Quoted' })] -f "$($Fact.Text)".Trim()
        if ($Undated) { return $quoted }
        return (Add-LambekFactAge -Sentence $quoted -Fact $Fact -Language $Language)
    }
    # Without the words it was told in (a line of an older journal): what it was about, then what
    if ($Fact.PSObject.Properties['What'] -and $Fact.What) { $what = $Fact.What }
    else { $what = Get-LambekStepSentence -Step ([pscustomobject]@{ Action = $Fact.Action; Parameters = $Fact.Parameters; Output = $null }) -Language $Language -Units $lexicon.Answer.Units -Unchecked }
    # (in the middle of a sentence: "about you: delete the files...", not "Delete the files....")
    $what = "$what".Trim().TrimEnd('.')
    if ($what -cmatch '^\p{Lu}\p{Ll}') { $what = $what.Substring(0, 1).ToLowerInvariant() + $what.Substring(1) }
    $who = $say['Speaker']
    if ($Fact.Agent -ne 'speaker') { $who = $Fact.Name }
    $when = ''
    if ($Fact.Time) { $when = $say['When'] -f $Fact.Time }
    # "yesterday" told another day is said as the day it was
    if ($Fact.PSObject.Properties['PreviousHash'] -and $Fact.Day) { $when = $say['When'] -f $Fact.Day }
    $shape = 'Fact'
    if ($Fact.Wish) { $shape = 'FactWished' }
    return $say[$shape] -f $who, $what, $when
}

function Add-LambekFactAge {
    param([string] $Sentence, [pscustomobject] $Fact, [string] $Language)

    # What holds for a time is said with the day it was told, when that was another day: "Vous avez faim (dit le
    # 6 octobre 2026)." Lambek does not know whether it still holds, so it says when it was told, never that it stopped.
    # What a thing is ("Rex est un chien") and a general rule ("tous les chats aiment le lait") are said as they are:
    # what one is does not wear off (Avicenna's dhati, against the wasfi that holds while it is so)
    if (-not $Sentence -or -not ($Fact.PSObject.Properties['Told'] -and $Fact.Told)) { return $Sentence }
    $today = (Get-LambekNow).ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    if ([string]::CompareOrdinal("$($Fact.Told)", $today) -ge 0) { return $Sentence }
    if (Test-LambekFactLasting -Fact $Fact) { return $Sentence }
    $lexicon = Get-LambekLexicon -Language $Language
    $day = $null
    if ($lexicon.Facts) { $day = Format-LambekFactDate -Value "$($Fact.Told)" -Precision '11' -Facts $lexicon.Facts }
    $said = $(if ($day -and $lexicon.Dialogue.Say['ToldOn']) { $lexicon.Dialogue.Say['ToldOn'] -f $day } else { " ($($Fact.Told))" })
    # (inside the sentence, before its last mark)
    $end = [regex]::Match($Sentence, '[.!?\u00bb"]*$')
    return $Sentence.Substring(0, $end.Index) + $said + $end.Value
}

function Test-LambekFactLasting {
    param([pscustomobject] $Fact)

    # Whether a thing told says what one is, or a rule about every one of a kind: read again as a general rule, or as one
    # being of a kind ("Rex est un chien": a kind after an article). What one is like or does, or how one is, is not
    $text = $(if ($Fact.PSObject.Properties['Text']) { "$($Fact.Text)" } else { '' })
    $language = $(if ($Fact.PSObject.Properties['Language']) { "$($Fact.Language)" } else { '' })
    if (-not $text -or -not $language -or ($Fact.PSObject.Properties['Condition'] -and $Fact.Condition)) { return $false }
    $plain = ((($text.Trim() -replace '[.!;]+\s*$', '') -replace ',', ' ') -replace '\s+', ' ').Trim()
    if ($plain -notmatch "^[\p{L}'\u2019 -]+$") { return $false }
    $read = Read-LambekCategorySentence -Sentence $plain -Language $language
    if (-not $read) { return $false }
    if ($read.Kind -in 'all', 'no', 'some', 'somenot') { return $true }
    if ($read.Kind -notin 'is', 'isnot' -or -not $read.Written) { return $false }
    $articles = @((Get-LambekCategoryVocabulary -Language $language).Data['Articles'] | Where-Object { $_ })
    return (@("$($read.Written.Predicate)".Trim() -split '\s+')[0] -in $articles)
}

function Get-LambekFactSentence {
    param([pscustomobject] $Fact, [string] $Register = 'vous')

    # The words told, turned to the other side, when reading them again gives the same thing; nothing otherwise
    if (-not ($Fact.PSObject.Properties['Text'] -and $Fact.Text -and $Fact.Language)) { return $null }
    # (a general rule told, "tous les chats sont noirs", is read again as one)
    if ("$($Fact.Action)" -eq 'verb:category') { return Get-LambekCategorySaid -Fact $Fact -Register $Register }
    $words = "$($Fact.Text)"
    if ($Fact.PSObject.Properties['Said'] -and $Fact.Said) { $words = "$($Fact.Said)" }
    $sentence = ConvertTo-LambekOtherSide -Text $words -Language $Fact.Language -Register $Register
    if ($sentence -and (Test-LambekSaidBack -Fact $Fact -Sentence $sentence)) { return $sentence }
    return $null
}

function Get-LambekToldAnswer {
    [CmdletBinding()]
    param(
        # What is asked: the actions the verb names, the values given, who, when
        [Parameter(Mandatory)]
        [pscustomobject] $Asked,

        [Parameter(Mandatory)]
        [string] $Language,

        [string] $Register = 'vous'
    )

    # The answer to a question about what was told: the things told that agree with every word of the question,
    # and what follows from them by the rules told. It never says more than that, and says so when nothing was told
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    if ($Asked.PSObject.Properties['Forget'] -and $Asked.Forget) { return $say['Forgotten'] }
    # "pourquoi ?": what the last answer rested on
    if ($Asked.PSObject.Properties['Kind'] -and $Asked.Kind -eq 'why') { return Get-LambekWhyAnswer -Language $Language -Register $Register }
    $told = @((Get-LambekTold).ToArray())
    # What was told before this conversation comes from the journal; what is in both is said once, and what a later
    # thing told took back is not said ("non, ma soeur habite a Paris")
    $here = @($told | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
    $before = @((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $here -and -not ($_.PSObject.Properties['Replaced'] -and $_.Replaced) })
    # Lines of the journal changed outside Lambek are never used, and it is said
    $doubt = ''
    if ($script:ToldDoubt -gt 0) { $doubt = "`n$(Format-LambekPlural -Template $say['Doubt'] -Language $Language -Values @([int] $script:ToldDoubt))" }
    # A question about anything: what nobody told is not known, and it is said so
    $anything = -not $Asked.All -and @($Asked.Actions | Where-Object { "$_".StartsWith('verb:') }).Count -gt 0
    if ($Asked.PSObject.Properties['Kind'] -and $Asked.Kind -eq 'count') { $anything = $true }
    Set-LambekLastProof
    if ($told.Count + $before.Count -eq 0) { return "$($say[$(if ($anything) { 'NotKnown' } else { 'NothingTold' })])$doubt" }
    # Everything held, and what follows from it by the rules told
    $all = @(Get-LambekDeduced -Facts (@($told) + @($before)))
    # "combien de chats avons-nous ?": counted and added up from what was told
    if ($Asked.PSObject.Properties['Kind'] -and $Asked.Kind -eq 'count') {
        $counted = Get-LambekCountAnswer -Asked $Asked -Facts (@($before) + @($all | Where-Object { $before -notcontains $_ })) -Language $Language -Register $Register
        if ($counted) { return "$counted$doubt" }
        return "$($say['NotKnown'])$doubt"
    }
    # The question is a rule of the logic, and everything held its facts: the answers are what the logic proves.
    # What was told here, what was told before, and what Lambek deduced from them are said apart
    $proved = @(Find-LambekTold -Asked $Asked -Facts $all)
    $isDeduced = { param($fact) [bool] ($fact.PSObject.Properties['Deduced'] -and $fact.Deduced) }
    $found = @($proved | Where-Object { -not (& $isDeduced $_.Fact) -and $told -contains $_.Fact })
    $older = @($proved | Where-Object { -not (& $isDeduced $_.Fact) -and $told -notcontains $_.Fact })
    $deduced = @($proved | Where-Object { & $isDeduced $_.Fact })
    if ($proved.Count -eq 0) {
        # Nothing held says it, but a rule told would: it is said on what condition
        $only = Get-LambekOnlyIf -Asked $Asked -Facts $all -Language $Language -Register $Register
        if ($only) { return "$only$doubt" }
        return "$($say[$(if ($anything) { 'NotKnown' } else { 'NotTold' })])$doubt"
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    # Answers that say the opposite of each other: both are kept and it is said first
    $answered = @($proved | ForEach-Object { $_.Fact })
    $disagree = @($proved | Where-Object { @(Get-LambekContrary -Fact $_.Fact -Facts $answered).Count -gt 0 }).Count -gt 0
    if ($disagree) { $lines.Add($say['Contradicted']) }
    $reasonAsked = $Asked.PSObject.Properties['Wanted'] -and $Asked.Wanted -eq 'reason'
    $explain = {
        param($answer)
        $deduced = $answer.Fact.PSObject.Properties['Deduced'] -and $answer.Fact.Deduced
        # "why...": the reasons told with it, or that none was (a thing deduced has its own: what it was deduced with)
        if ($reasonAsked) {
            $reasons = @(Get-LambekReason -Fact $answer.Fact -Facts $all)
            foreach ($reason in $reasons) { $lines.Add("  $($say['BecauseOf'] -f (Format-LambekFact -Fact $reason -Language $Language -Register $Register))") }
            if ($reasons.Count -eq 0 -and -not $deduced) { $lines.Add("  $($say['NoReason'])") }
        }
        foreach ($other in @(Get-LambekContrary -Fact $answer.Fact -Facts $all | Where-Object { $answered -notcontains $_ })) { $lines.Add("  $($say['ButAlso'] -f (Format-LambekFact -Fact $other -Language $Language -Register $Register))") }
        # What it was deduced with is said: the answer can be checked
        foreach ($reason in $answer.Because) { $lines.Add("  $($say['Because'] -f (Format-LambekFact -Fact $reason -Language $Language -Register $Register -Bare))") }
    }
    if ($found.Count -gt 0) {
        if (-not $disagree) { $lines.Add($say['Recalled']) }
        foreach ($answer in $found) {
            $lines.Add("- $(Format-LambekFact -Fact $answer.Fact -Language $Language -Register $Register)")
            & $explain $answer
        }
    }
    if ($older.Count -gt 0) {
        $lines.Add($say['RecalledBefore'])
        foreach ($answer in $older) {
            $lines.Add("- $($say['OnDay'] -f $answer.Fact.Told, (Format-LambekFact -Fact $answer.Fact -Language $Language -Register $Register -Undated))")
            & $explain $answer
        }
    }
    if ($deduced.Count -gt 0) {
        $lines.Add($say['Deduced'])
        foreach ($answer in $deduced) {
            $lines.Add("- $(Format-LambekFact -Fact $answer.Fact -Language $Language -Register $Register)")
            & $explain $answer
        }
    }
    # What this answer rests on, for a "pourquoi ?" after it: what was told, and what the deductions used
    $used = [System.Collections.Generic.List[object]]::new()
    foreach ($answer in @($found) + @($older) + @($deduced)) {
        foreach ($item in @(Get-LambekProofLeaf -Fact $answer.Fact) + @($answer.Because)) { if (-not $used.Contains($item)) { $used.Add($item) } }
    }
    # (and what it says: each thing answered, in the shape it is held in, "habiter(agent(...), place(lyon))|")
    $said = @(@($found) + @($older) + @($deduced) | ForEach-Object { Get-LambekFactCore -Fact $_.Fact } | Where-Object { $_ })
    Set-LambekLastProof -Facts $used.ToArray() -Conclusion $said
    return "$($lines -join "`n")$doubt"
}

function Get-LambekSaidTime {
    param([pscustomobject] $Request)

    # When: the longest words of time in the sentence, as the user wrote them
    $dialogue = (Get-LambekLexicon -Language $Request.Language).Dialogue
    $text = " $(@($Request.Tokens) -join ' ') "
    if (-not $dialogue['Times']) { return $null }
    foreach ($phrase in @($dialogue['Times'].Keys) | Sort-Object { -$_.Length }, { $_ }) {
        if ($text.Contains(" $phrase ")) { return Get-LambekWritten -Request $Request -Words @($phrase -split ' ') }
    }
    return $null
}

function Get-LambekWritten {
    param([pscustomobject] $Request, [string[]] $Words)

    # The words as the user wrote them, with their accents and capitals
    $written = @{}
    foreach ($match in [regex]::Matches("$($Request.Original)", '[\p{L}\p{N}]+')) {
        $plain = ConvertTo-LambekNormalizedText -Text $match.Value
        if (-not $written.ContainsKey($plain)) { $written[$plain] = $match.Value }
    }
    # A number as it was written ("two brothers", not "_number_ brothers"): the words of number one after the other;
    # with several numbers in the sentence, the value read
    $numbers = @()
    $known = $null
    if ($Request.PSObject.Properties['Language'] -and $Request.Language) { $known = (Get-LambekLexicon -Language $Request.Language).Numbers }
    $span = @()
    foreach ($match in @([regex]::Matches("$($Request.Original)", '[\p{L}\p{N}]+')) + @($null)) {
        $plain = if ($match) { ConvertTo-LambekNormalizedText -Text $match.Value } else { '' }
        if ($plain -match '^\d+$' -or ($known -and $plain -and $known.Contains($plain))) { $span += $match.Value; continue }
        if ($span.Count -gt 0) { $numbers += ($span -join ' '); $span = @() }
    }
    $values = @($Request.Entities | Where-Object { $_.Type -eq 'number' } | ForEach-Object { "$($_.Raw)" })
    # (and any other thing read as one, as it was written: "_duration_" is "3 days", the first of its kind not said yet)
    $others = @{}
    $said = @(foreach ($word in $Words) {
            if ($word -eq '_number_') { if ($numbers.Count -eq 1) { $numbers[0] } elseif ($values.Count -gt 0) { $values[0] } else { $word } }
            elseif ($word -match '^_([a-z]+)_$' -and $Request.PSObject.Properties['Entities']) {
                $type = $Matches[1]
                $these = @($Request.Entities | Where-Object { "$($_.Type)" -eq $type -and $_.Raw })
                $at = $(if ($others.ContainsKey($type)) { $others[$type] } else { 0 })
                if ($at -lt $these.Count) { $others[$type] = $at + 1; "$($these[$at].Raw)" } else { $word }
            }
            elseif ($written.ContainsKey($word)) { $written[$word] }
            else { $word }
        })
    return ($said -join ' ')
}

function Get-LambekAsked {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Request,

        [Parameter(Mandatory)]
        [pscustomobject] $Grammar,

        [Parameter(Mandatory)]
        [pscustomobject] $Act,

        # The actions the words of the sentence may name
        [object[]] $Candidates = @()
    )

    # What a question about the past asks for: "what did I delete yesterday" asks for what was told
    # with that verb, by that person, at that time, and with every value the question names
    if ($Act.Rule -eq 'forget') { return [pscustomobject]@{ Forget = $true } }
    if ($Act.Rule -eq 'told') { return [pscustomobject]@{ All = $true; Actions = @(); Parameters = [ordered]@{}; Person = $null; Time = $null; Day = $null } }
    if ($Act.Rule -ne 'recall' -or -not $Act.Subject) { return $null }
    $verb = @($Request.Words)[$Act.Subject.Verb]
    $actions = @($Candidates | ForEach-Object { $_.Action } | Where-Object { $verb -in $_.Verbs })
    if ($actions.Count -eq 0) { return $null }
    $values = [ordered]@{}
    if (@($Request.Entities | Where-Object { $_.Type -ne 'number' }).Count -gt 0) {
        $values = (Get-LambekParameter -Action $actions[0] -Request $Request -Grammar $Grammar).Values
    }
    [pscustomobject]@{
        All        = $false
        Actions    = @($actions | ForEach-Object { $_.Id })
        Parameters = $values
        Person     = $Act.Subject.Person
        Time       = Get-LambekSaidTime -Request $Request
        Day        = Get-LambekSaidDay -Request $Request
    }
}

function ConvertTo-LambekGeneralFact {
    [CmdletBinding()]
    param(
        # The sentence read with the words of the dictionary: who, the verb, what, where
        [Parameter(Mandatory)]
        [pscustomobject] $Reading,

        [Parameter(Mandatory)]
        [pscustomobject] $Request
    )

    # A thing told about anything, in the same shape as a thing told about an action of a pack:
    # the verb stands where the action stood, and what goes with it where the values stood
    $when = Get-LambekSaidTime -Request $Request
    $who = 'agent(speaker)'
    if ($Reading.Agent -ne 'speaker') { $who = "agent(""$($Reading.Name)"")" }
    $roles = @($who) + @(foreach ($key in $Reading.Roles.Keys) { "$key(""$($Reading.Roles[$key])"")" })
    # What is said, with or without "not": two things told are contrary when only that differs, about the same day
    $inner = "$($Reading.Verb)($($roles -join ', '))"
    $day = Get-LambekSaidDay -Request $Request
    $negated = [bool] ($Reading.PSObject.Properties['Negated'] -and $Reading.Negated)
    $form = "told($inner"
    if ($negated) { $form = "told(not($inner)" }
    if ($when) { $form += ", time(""$when"")" }
    [pscustomobject]@{
        Action     = "verb:$($Reading.Verb)"
        Parameters = $Reading.Roles
        What       = $Reading.What
        Agent      = $Reading.Agent
        Name       = $Reading.Name
        Wish       = $false
        Time       = $when
        Day        = Get-LambekSaidDay -Request $Request
        Told       = $null
        Text       = "$($Request.Original)"
        # The words said with the pronoun replaced by the one it stands for ("elle travaille" is "ma soeur travaille")
        Said       = $(if ($Reading.PSObject.Properties['Resolved'] -and $Reading.Resolved) { Get-LambekSaidFor -Text "$($Request.Original)" -Resolved $Reading.Resolved } else { $null })
        Language   = $Request.Language
        Hash       = $null
        Negated    = $negated
        Core       = "$inner|$day"
        Form       = "$form)"
    }
}

function ConvertTo-LambekGeneralAsked {
    param([pscustomobject] $Reading, [pscustomobject] $Request)

    # A question about anything: what was told with that verb, about that one, and that says what is asked
    # ("qu'est-ce que je fais": "faire" asking for what is done stands for any verb that is done)
    $general = (Get-LambekLexicon -Language $Request.Language).Dialogue['General']
    $doing = $Reading.Asked -eq 'object' -and $Reading.Roles.Count -eq 0 -and $general -and (ConvertTo-LambekNormalizedText -Text "$($Reading.Verb)") -in @($general['Doing'])
    [pscustomobject]@{
        Doing      = $doing
        All        = $false
        Actions    = @("verb:$($Reading.Verb)")
        Parameters = $Reading.Roles
        Person     = $Reading.Agent
        Name       = $Reading.Name
        Wanted     = $Reading.Asked
        # "what is my name": with "be", the two sides can be told either way round
        Either     = [bool] $Reading.Helper
        Time       = Get-LambekSaidTime -Request $Request
        Day        = Get-LambekSaidDay -Request $Request
    }
}

function Get-LambekSaidFor {
    param([string] $Text, [pscustomobject] $Resolved)

    # The sentence with the pronoun in the place of the one it stands for: the first time it is said, as it was written
    $pattern = '(?i)(?<![\p{L}])' + [regex]::Escape($Resolved.Pronoun) + '(?![\p{L}])'
    return ([regex] $pattern).Replace($Text, $Resolved.Antecedent.Replace('$', '$$'), 1)
}

function Get-LambekContrary {
    param([pscustomobject] $Fact, [object[]] $Facts)

    # The things told that say the opposite: the same verb, the same one, the same complements in any order, the same day,
    # but one says "not". Both are kept, and both are said (four-valued logic of Belnap: a contradiction stays local).
    # A thing of this conversation is also in the journal: it is said once
    if (-not $Fact.PSObject.Properties['Core'] -or -not $Fact.Core) { return @() }
    $mine = [bool] ($Fact.PSObject.Properties['Negated'] -and $Fact.Negated)
    return @((Get-LambekBoard).Contraries($Fact, "$($Fact.Core)", $mine, [object[]] @($Facts)))
}

function Get-LambekReason {
    param([pscustomobject] $Fact, [object[]] $Facts)

    # The things told as the reason of this one ("...because she works in Lyon"), once each
    if (-not $Fact.PSObject.Properties['Core'] -or -not $Fact.Core) { return @() }
    return @((Get-LambekBoard).Reasons("$($Fact.Core)", [object[]] @($Facts)))
}
