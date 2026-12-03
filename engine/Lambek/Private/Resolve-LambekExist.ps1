function Resolve-LambekExist {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # How many there are of a thing, told and asked: "il y a 3 chats", "there are three cats", "es gibt 3 Katzen";
    # "combien y a-t-il de chats ?", "how many cats are there?", "wie viele Katzen gibt es?". Said with the words of
    # the language that say something is there (Dialogue.General.Exist, learned where English says "there is" and
    # "there are"), at the head of a sentence and before how many; asked with the words that ask how many. What is told
    # is kept as told; a new number told of the same thing takes the place of the last one, and it is said; what is
    # asked is answered with the number told and the sentence it was told in, or that it was not told. "Il y a" is never
    # read as someone who has ("Minou y a 3 chats")
    if ($Text -notmatch '\p{L}') { return $null }
    $detected = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms -Letters
    $languages = @(@($detected) + @(Get-LambekAvailableLanguage | Where-Object { $_ -ne $detected } | Sort-Object))
    foreach ($language in $languages) {
        $general = (Get-LambekLexicon -Language $language).Dialogue['General']
        $exists = @(Get-LambekExistWord -Language $language)
        if ($exists.Count -eq 0) { continue }
        # (one sentence, a question when it ends with its mark)
        $said = $Text.Trim()
        if ($said -match '[.!?;]\s+\S') { return $null }
        $sentence = [pscustomobject]@{ Original = $said; Text = $said.TrimEnd('.', '!', '?', ';').Trim(); Question = $said.EndsWith('?') }
        $tokens = [string[]] @(ConvertTo-LambekExistToken -Text $sentence.Text)
        if ($tokens.Count -lt 2) { continue }
        if ($sentence.Question) {
            $asked = Read-LambekExistQuestion -Tokens $tokens -Exists $exists -General $general
            if (-not $asked) { continue }
            return Get-LambekExistAnswer -Noun $asked -Language $language
        }
        $told = Read-LambekExistTold -Sentence $sentence -Tokens $tokens -Exists $exists -Language $language
        if (-not $told) { continue }
        return Add-LambekExistTold -Told $told -Sentence $sentence -Language $language
    }
    return $null
}

function ConvertTo-LambekExistToken {
    param([string] $Text)

    # The words, plain, without what is between them ("c'e" is "c e", "a-t-il" is "a t il")
    return [string[]] @([regex]::Matches((ConvertTo-LambekNormalizedText -Text $Text), '[\p{L}\p{N}]+') | ForEach-Object { $_.Value })
}

function Get-LambekExistWord {
    param([string] $Language)

    # The words of the language that say something is there, each as its plain words ("il y a", "es gibt", "ci sono")
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    if (-not $general -or -not $general.Contains('Exist')) { return }
    foreach ($phrase in @($general['Exist'])) {
        if (-not $phrase) { continue }
        $words = [string[]] @(ConvertTo-LambekExistToken -Text "$phrase")
        if ($words.Count -gt 0) { , $words }
    }
}

function Read-LambekExistTold {
    param([pscustomobject] $Sentence, [string[]] $Tokens, [object[]] $Exists, [string] $Language)

    # "il y a 3 chats": the words that say it is there, first, then how many, then the thing, one or two words
    foreach ($exist in @($Exists | Sort-Object { -$_.Count })) {
        if ($Tokens.Count -lt $exist.Count + 2) { continue }
        if ((@($Tokens[0..($exist.Count - 1)]) -join ' ') -ne ($exist -join ' ')) { continue }
        $rest = @($Tokens | Select-Object -Skip $exist.Count) -join ' '
        $digits = [LambekNumberWords]::Digitize($rest, $Language)
        $match = [regex]::Match("$digits", '^(\d+)\s+(\p{L}+(?:\s\p{L}+)?)$')
        if (-not $match.Success) { continue }
        # (the thing as it was written: "Katzen")
        $thing = $match.Groups[2].Value
        $count = @($thing -split ' ').Count
        $written = @([regex]::Matches("$($Sentence.Text)", '\p{L}+') | ForEach-Object { $_.Value })
        if ($written.Count -ge $count -and (ConvertTo-LambekNormalizedText -Text (@($written | Select-Object -Last $count) -join ' ')) -eq $thing) { $thing = @($written | Select-Object -Last $count) -join ' ' }
        return [pscustomobject]@{ Number = [int] $match.Groups[1].Value; Thing = $thing }
    }
    # "il n'y a pas de chat", "there are no cats", "es gibt keine Katzen", "no hay gatos", "er zijn geen katten": the
    # same said with the words that say not (Dialogue.General.Negations and Not, and the words of logic that say none,
    # "kein", "geen", "aucun"), and no number: none of the thing. The words the negation puts before the thing ("de",
    # "d'") are left out with it; a sentence with only those, and no word that says not, is not read so
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $logic = Get-LambekLogicWord -Language $Language
    $nots = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($word in @(@($general['Negations']) + @($general['Not']))) { if ($word) { [void] $nots.Add((ConvertTo-LambekNormalizedText -Text "$word")) } }
    if ($logic -and $logic.Kinds) { foreach ($key in @($logic.Kinds.Keys)) { if ("$($logic.Kinds[$key])" -eq 'no') { [void] $nots.Add((ConvertTo-LambekNormalizedText -Text "$key")) } } }
    $before = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    if ($logic -and $logic.Negated) { [void] $before.Add((ConvertTo-LambekNormalizedText -Text "$($logic.Negated)")) }
    if ($logic -and $logic.Elided) { foreach ($key in @($logic.Elided.Keys)) { [void] $before.Add((ConvertTo-LambekNormalizedText -Text ("$($logic.Elided[$key])" -replace "['\u2019]", ''))) } }
    $kept = [string[]] @($Tokens | Where-Object { -not $nots.Contains($_) -and -not $before.Contains($_) })
    if ($kept.Count -eq $Tokens.Count -or @($Tokens | Where-Object { $nots.Contains($_) }).Count -eq 0) { return $null }
    foreach ($exist in @($Exists | Sort-Object { -$_.Count })) {
        if ($kept.Count -lt $exist.Count + 1 -or $kept.Count -gt $exist.Count + 2) { continue }
        if ((@($kept[0..($exist.Count - 1)]) -join ' ') -ne ($exist -join ' ')) { continue }
        $words = @($kept | Select-Object -Skip $exist.Count)
        if (@($words | Where-Object { $_ -notmatch '^\p{L}+$' }).Count -gt 0) { continue }
        if ("$([LambekNumberWords]::Digitize(($words -join ' '), $Language))" -match '\d') { continue }
        # (the thing as it was written, the last words of the sentence: "Katzen", "chat")
        $thing = $words -join ' '
        $written = @([regex]::Matches("$($Sentence.Text)", '\p{L}+') | ForEach-Object { $_.Value })
        if ($written.Count -ge $words.Count -and (ConvertTo-LambekNormalizedText -Text (@($written | Select-Object -Last $words.Count) -join ' ')) -eq $thing) { $thing = @($written | Select-Object -Last $words.Count) -join ' ' }
        return [pscustomobject]@{ Number = 0; Thing = $thing }
    }
    return $null
}

function Read-LambekExistQuestion {
    param([string[]] $Tokens, [object[]] $Exists, $General)

    # "combien y a-t-il de chats ?", "how many cats are there?": the words that ask how many, the words that say it is
    # there in any order, and one thing; nothing else
    $how = Find-LambekPhrase -Tokens $Tokens -Phrases @($General['HowMany'])
    if (-not $how) { return $null }
    $left = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $Tokens.Count; $i++) { if ($i -lt $how.At -or $i -ge $how.At + $how.Length) { $left.Add($Tokens[$i]) } }
    foreach ($exist in @($Exists | Sort-Object { -$_.Count })) {
        $rest = [System.Collections.Generic.List[string]]::new($left)
        $all = $true
        foreach ($word in $exist) { if (-not $rest.Remove($word)) { $all = $false; break } }
        if (-not $all) { continue }
        # (what links the number to the thing, "de chats", and the letters a verb puts before its subject, "a-t-il")
        $things = @($rest | Where-Object { $_ -notin @($General['CountOf']) -and $_.Length -gt 1 })
        if ($things.Count -ne 1) { continue }
        return $things[0]
    }
    return $null
}

function Get-LambekExistTold {
    param([string] $Thing, [string] $Language)

    # The things told of how many there are of a thing, the last first: those whose thing has the same lemma
    $dictionary = Get-LambekDictionary -Language $Language
    $lemmas = {
        param([string] $word)
        $plain = ConvertTo-LambekNormalizedText -Text $word
        $set = [System.Collections.Generic.HashSet[string]]::new()
        [void] $set.Add($plain)
        if ($dictionary) { foreach ($lemma in @($dictionary.Lemmas($plain, $Language) | Where-Object { $_.Pos -eq 'n' })) { [void] $set.Add((ConvertTo-LambekNormalizedText -Text "$($lemma.Lemma)")) } }
        return , $set
    }
    $wanted = & $lemmas (@($Thing -split '\s+')[0])
    $told = @((Get-LambekTold).ToArray())
    $here = @($told | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
    $before = @((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $here })
    $found = @(foreach ($fact in @($before) + @($told)) {
            if (-not $fact -or "$($fact.Action)" -ne 'verb:exist' -or "$($fact.Language)" -ne $Language) { continue }
            if ($fact.PSObject.Properties['Replaced'] -and $fact.Replaced) { continue }
            $thing = "$(Get-LambekExistValue -Fact $fact -Name 'thing')"
            if (-not (& $lemmas (@($thing -split '\s+')[0])).Overlaps($wanted)) { continue }
            $fact
        })
    [array]::Reverse($found)
    return $found
}

function Add-LambekExistTold {
    param([pscustomobject] $Told, [pscustomobject] $Sentence, [string] $Language)

    # Kept as told, and said back; the last number told of the same thing taken back, and said
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $text = "$($Sentence.Original)".Trim().TrimEnd('.', '!', ';').Trim()
    $form = "exist($($Told.Number)|$(ConvertTo-LambekNormalizedText -Text $Told.Thing))"
    $fact = [pscustomobject]@{
        Action     = 'verb:exist'
        Parameters = [ordered]@{ number = "$($Told.Number)"; thing = $Told.Thing }
        What       = $text
        Agent      = 'world'
        Name       = ''
        Wish       = $false
        Time       = $null
        Day        = $null
        Told       = $null
        Text       = $text
        Said       = $null
        Language   = $Language
        Hash       = $null
        Negated    = $false
        Core       = "$form|"
        Form       = $form
        Joined     = $null
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    $last = @(Get-LambekExistTold -Thing $Told.Thing -Language $Language)
    $shape = 'Noted'
    if ($script:Incognito) { $shape += 'Here' }
    $lines.Add(($say[$shape] -f (Format-LambekFact -Fact $fact -Language $Language -Register 'vous')))
    $taken = @($last | Where-Object { "$(Get-LambekExistValue -Fact $_ -Name 'number')" -ne "$($Told.Number)" })
    foreach ($old in $taken) { Set-LambekToldReplaced -Fact $old -By $fact }
    if ($taken.Count -gt 0) {
        if ($data['Replaced']) { $lines.Add($data['Replaced']) }
        foreach ($old in $taken) { $lines.Add("- $(Format-LambekFact -Fact $old -Language $Language -Register 'vous' -Bare)") }
    }
    # (the same number told again is not told twice)
    $facts = @(if (@($last | Where-Object { "$(Get-LambekExistValue -Fact $_ -Name 'number')" -eq "$($Told.Number)" }).Count -eq 0) { $fact })
    Set-LambekLastProof
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
}

function Get-LambekExistAnswer {
    param(
        [string] $Noun,
        [string] $Language,
        # Only the first line of the answer, nothing said nor kept: for a number worked out again (Get-LambekDerivationVerdict)
        [switch] $Check
    )

    # The number told of the thing, with the sentence it was told in; or that it was not told
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $found = @(Get-LambekExistTold -Thing $Noun -Language $Language)
    if ($Check -and $found.Count -eq 0) { return $null }
    if ($found.Count -eq 0) {
        Set-LambekLastProof
        # ("cela ne m'a pas ete dit"; where the language has learned no words for it, that it is not known)
        $unknown = $(if ($say['NotTold']) { $say['NotTold'] } else { $say['NotKnown'] })
        return [pscustomobject]@{ Language = $Language; Reply = $unknown; Facts = @() }
    }
    $fact = $found[0]
    $number = [int] "$(Get-LambekExistValue -Fact $fact -Name 'number')"
    $lines = [System.Collections.Generic.List[string]]::new()
    # (the number and the thing as told, where the language has learned no words for it)
    $shape = $(if ($say['Count']) { $say['Count'] } else { '{0} {1}.' })
    $first = $shape -f "$number", "$(Get-LambekExistValue -Fact $fact -Name 'thing')"
    $first = $first.Substring(0, 1).ToUpperInvariant() + $first.Substring(1)
    if ($Check) { return $first }
    $lines.Add($first)
    $lines.Add("- $(Format-LambekFact -Fact $fact -Language $Language -Register 'vous')")
    Set-LambekLastProof -Facts @($fact)
    # (the number, and the sentence it rests on, kept so that when it is taken back it can be said that the number no
    # longer holds)
    Add-LambekDerivation -Item ([pscustomobject]@{ Noun = $Noun }) -Key "exist:$(ConvertTo-LambekNormalizedText -Text $Noun)" -Verdict 'true' -Sentence $first.Trim().TrimEnd('.') `
        -Facts @($fact) -Check @{ Kind = 'exist'; Noun = $Noun; Language = $Language; Said = $first }
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = @() }
}

function Get-LambekExistValue {
    param([pscustomobject] $Fact, [string] $Name)

    # A value of a thing told of how many there are, told here (Parameters) or before, read back from the journal
    # (Values)
    if ($Fact.PSObject.Properties['Values'] -and $Fact.Values) { return "$($Fact.Values[$Name])" }
    if ($Fact.PSObject.Properties['Parameters'] -and $Fact.Parameters) { return "$($Fact.Parameters[$Name])" }
    return ''
}
