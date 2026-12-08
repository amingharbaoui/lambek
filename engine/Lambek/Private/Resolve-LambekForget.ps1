function Resolve-LambekForget {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # "Oublie que Rex est un chien", "Forget that Rex is a dog", "Vergiss, dass Rex ein Hund ist": that one thing told
    # is forgotten, and it alone, here and in the journal, as if it had never been told (Remove-LambekToldFact). It is
    # said back, with what had been concluded from it and no longer holds ("Rex aboie"). The words are those of each
    # language: the verb that asks to forget, as its lemma or a form said to ask it, then the word that opens what
    # follows ("que", "dass"); what follows must read as a sentence told, else nothing is taken here
    if ($Text -notmatch '\p{L}') { return $null }
    $tokens = @(($Text.Trim() -replace '[.!;]+$', '').Trim() -split '\s+' | Where-Object { $_ })
    if ($tokens.Count -lt 3) { return $null }
    # The word that opens what follows comes first, as it is the quickest to look for: just after the verb or after one
    # word more ("Vergessen Sie, dass", "Oubliez donc que"); written joined to the next word ("qu'Alice") it is the
    # beginning of a word that opens it. Only the languages where it is found are read further
    $clauses = @{}
    foreach ($language in @(Get-LambekAvailableLanguage)) {
        $words = Get-LambekCategoryEmbeddingWord -Language $language
        if ($words.Forgetting.Count -eq 0 -or $words.That.Count -eq 0) { continue }
        for ($i = 1; $i -le [Math]::Min(2, $tokens.Count - 2); $i++) {
            $token = $tokens[$i] -replace '[,:]+$', ''
            $plain = ConvertTo-LambekNormalizedText -Text $token
            if ($words.That.Contains($plain)) { $clauses[$language] = ($tokens[($i + 1)..($tokens.Count - 1)] -join ' '); break }
            $cut = $token.IndexOfAny([char[]] @([char] 0x27, [char] 0x2019))
            if ($cut -gt 0 -and $cut -lt $token.Length - 1) {
                $head = ConvertTo-LambekNormalizedText -Text $token.Substring(0, $cut)
                if (@($words.That | Where-Object { $_.Length -gt $head.Length -and $_.StartsWith($head) }).Count -gt 0) {
                    $clauses[$language] = (@($token.Substring($cut + 1)) + @($tokens | Select-Object -Skip ($i + 1))) -join ' '
                    break
                }
            }
        }
    }
    if ($clauses.Count -eq 0) { return $null }
    # Then the verb before it, in the language the message reads as first
    $detected = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms -Letters
    $languages = @(@($detected) + @($clauses.Keys | Where-Object { $_ -ne $detected } | Sort-Object) | Where-Object { $_ -and $clauses.ContainsKey($_) })
    $first = ConvertTo-LambekNormalizedText -Text ($tokens[0] -replace '[,:]+$', '')
    foreach ($language in $languages) {
        $words = Get-LambekCategoryEmbeddingWord -Language $language
        $forgetting = $words.Forgetting.Contains($first)
        # (a form of it: as the forms model reads it, else as the dictionary of the language does, "vergiss": vergessen)
        if (-not $forgetting) {
            $model = Get-LambekFormModel -Language $language
            if ($model) { $forgetting = $words.Forgetting.Contains((ConvertTo-LambekNormalizedText -Text $model.LemmaFor($first, 'VERB'))) }
        }
        if (-not $forgetting) {
            $book = Get-LambekDictionary -Language $language
            if ($book -is [LambekDictionary]) {
                $forgetting = @($book.Lemmas($first, $language) | Where-Object { "$($_.Pos)" -eq 'v' -and $words.Forgetting.Contains((ConvertTo-LambekNormalizedText -Text "$($_.Lemma)")) }).Count -gt 0
            }
        }
        if (-not $forgetting) { continue }
        $clause = $clauses[$language]
        $found = Find-LambekForgotten -Clause $clause -Language $language
        if (-not $found) { continue }
        return Remove-LambekCategoryTold -Gone $found.Gone -Near:([bool] ($found.PSObject.Properties['Near'] -and $found.Near)) -Language $language -Said $found.Said
    }
    return $null
}

function Find-LambekForgotten {
    param([string] $Clause, [string] $Language)

    # What was told that the sentence to forget says, the same whatever words said it: one compared with another
    # ("Max est plus grand que Tom"), its verb said last too ("dass Max groesser als Tom ist"); what someone believes
    # ("Alice croit que Rex est un chien"); how many of a kind ("au moins trois chats sont noirs"); a thing one is or
    # does, or a rule ("Rex est un chien", "tous les chiens aboient"). Nothing when the sentence reads as none of them; nothing found (Gone empty) when it reads as one that
    # was not told
    $sentence = ($Clause.Trim() -replace '[.!?;]+$', '').Trim()
    if (-not $sentence) { return $null }
    $read = $false
    # (one compared with another, or done on a day)
    # (its verb said last, as after "dass": said again with the verb after the one it is about, as a sentence alone)
    $words = @($sentence -split '\s+' | Where-Object { $_ })
    $tries = @($sentence)
    $alone = $sentence
    if ($words.Count -ge 3) {
        $model = Get-LambekFormModel -Language $Language
        $last = $(if ($model) { @($model.Read([string[]] $words))[-1] } else { $null })
        if ($last -and "$($last.Upos)" -in 'VERB', 'AUX') { $alone = (@($words[0], $words[-1]) + @($words[1..($words.Count - 2)])) -join ' '; $tries += $alone }
    }
    foreach ($try in $tries) {
        $pairs = @(Read-LambekComparison -Sentence $try -Language $Language | Where-Object { $_ -and $_.Kind -in 'compare', 'dated' })
        if ($pairs.Count -eq 0) { continue }
        $read = $true
        $forms = @($pairs | ForEach-Object { Get-LambekComparisonForm -Item $_ })
        $gone = @(Get-LambekComparisonKnown -Language $Language | Where-Object { (Get-LambekComparisonForm -Item $_.Item) -cin $forms } | ForEach-Object { $_.Fact })
        if ($gone.Count -gt 0) { return [pscustomobject]@{ Gone = $gone; Said = $try } }
        break
    }
    # (how many there are of a thing: "il y a 3 chats")
    $exists = @(Get-LambekExistWord -Language $Language)
    # (its verb said last too: "dass es 3 Katzen gibt", "dat er 3 katten zijn")
    if ($exists.Count -gt 0) {
        foreach ($try in $tries) {
            $said = [pscustomobject]@{ Original = $try; Text = $try; Question = $false }
            $there = Read-LambekExistTold -Sentence $said -Tokens ([string[]] @(ConvertTo-LambekExistToken -Text $try)) -Exists $exists -Language $Language
            if (-not $there) { continue }
            $read = $true
            $gone = @(Get-LambekExistTold -Thing $there.Thing -Language $Language | Where-Object { "$(Get-LambekExistValue -Fact $_ -Name 'number')" -eq "$($there.Number)" })
            if ($gone.Count -gt 0) { return [pscustomobject]@{ Gone = $gone; Said = $sentence } }
            break
        }
    }
    # (how many of a kind: "au moins trois chats sont noirs")
    $counting = Read-LambekCategoryTagged -Sentence $sentence -Language $Language -Counting
    if ($counting -and $counting.PSObject.Properties['Count'] -and $counting.Kind -in 'some', 'count') {
        $read = $true
        $form = ConvertTo-LambekCountForm -Item $counting
        $gone = @(Get-LambekCountKnown -Language $Language | Where-Object { (ConvertTo-LambekCountForm -Item $_.Item) -ceq $form } | ForEach-Object { $_.Fact })
        if ($gone.Count -gt 0) { return [pscustomobject]@{ Gone = $gone; Said = $sentence } }
    }
    $known = @(Get-LambekCategoryKnown -Language $Language)
    $match = {
        param($item)
        $signature = Get-LambekCategorySignature -Item $item
        @($known | Where-Object { (Get-LambekCategorySignature -Item $_.Item) -ceq $signature } | ForEach-Object { $_.Fact })
    }
    # (what someone believes, or does not; a rule told with "si", or one of two things told with "ou")
    $whole = Read-LambekCategorySentence -Sentence $sentence -Language $Language
    if ($whole -and $whole.Kind -in 'believe', 'notbelieve', 'if', 'or') {
        $read = $true
        $gone = @(& $match $whole)
        if ($gone.Count -gt 0) { return [pscustomobject]@{ Gone = $gone; Said = $sentence } }
    }
    # (a thing one is or does, or a rule)
    $item = Read-LambekCategoryClause -Sentence $sentence -Language $Language
    if ($item) {
        $read = $true
        $gone = @(& $match $item)
        if ($gone.Count -gt 0) { return [pscustomobject]@{ Gone = $gone; Said = $alone } }
    }
    if (-not $read) { return $null }
    # (read, and nothing told says it: only said when nothing told has all its words either, else it may have been told
    # in a way that cannot be forgotten yet; said so then)
    $plain = { param($text) @((ConvertTo-LambekNormalizedText -Text "$text") -split '[^\p{L}\p{N}]+' | Where-Object { $_.Length -ge 3 }) }
    $asked = @(& $plain $sentence | Select-Object -Unique)
    $all = @(@((Get-LambekTold).ToArray()) + @((Get-LambekToldJournal).ToArray()) | Where-Object { $_ -and -not ($_.PSObject.Properties['Replaced'] -and $_.Replaced) })
    $near = @($all | Where-Object { $seen = @(& $plain $(if ($_.PSObject.Properties['Text']) { $_.Text })); $asked.Count -gt 0 -and @($asked | Where-Object { $_ -notin $seen }).Count -eq 0 })
    return [pscustomobject]@{ Gone = @(); Near = ($near.Count -gt 0); Said = $alone }
}

function Remove-LambekCategoryTold {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The user asked for it in words: "forget that Rex is a dog".')]
    param(
        # What was told and is forgotten (Find-LambekForgotten); none: said so
        [object[]] $Gone,
        # Whether something told has all the words of the sentence to forget, though it does not say it
        [switch] $Near,
        [string] $Language,
        # The sentence to forget as it was said: what is forgotten of a sentence told of several ("Rex et Max sont des
        # chiens") is said in it, as that sentence is only forgotten for one of them
        [string] $Said
    )

    # What was told that says what the sentence to forget says, the same whatever words said it, is forgotten; then what
    # was concluded from it is worked out again from what is still told, and what no longer follows is said
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $gone = @($Gone | Where-Object { $_ })
    if ($gone.Count -eq 0) {
        # (a language that has learned no words for it says nothing here)
        $none = $(if ($Near) { $data['ForgotCannot'] } else { $data['ForgotNone'] })
        if (-not $none) { return $null }
        $script:ForgotNow = $true
        return [pscustomobject]@{ Language = $Language; Reply = $none; Facts = @() }
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    # (a language that has learned no words for it says it understood, and names the sentences alone)
    if ($data['Forgot']) { $lines.Add($data['Forgot']) }
    elseif ($say['Noted']) { $lines.Add(($say['Noted'] -f '').Trim()) }
    $shown = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    # (a sentence told of several is one that more than one thing told was kept from)
    $everything = @(@((Get-LambekTold).ToArray()) + @((Get-LambekToldJournal).ToArray()) | Where-Object { $_ -and $_.PSObject.Properties['Joined'] -and $_.Joined })
    $several = { param($fact) @($everything | Where-Object { "$($_.Joined)" -ceq "$($fact.Joined)" -and "$($_.Told)" -eq "$($fact.Told)" -and -not [object]::ReferenceEquals($_, $fact) -and -not ($_.PSObject.Properties['Hash'] -and $fact.PSObject.Properties['Hash'] -and $_.Hash -and "$($_.Hash)" -eq "$($fact.Hash)") }).Count -gt 0 }
    foreach ($fact in $gone) {
        $line = "- $(Format-LambekFact -Fact $fact -Language $Language -Register 'vous' -Bare)"
        if ($Said -and $fact.PSObject.Properties['Joined'] -and $fact.Joined -and (& $several $fact)) {
            $alone = ConvertTo-LambekOtherSide -Text $Said.Trim() -Language $Language -Register 'vous'
            if (-not $alone) { $alone = $Said.Trim() }
            $alone = $alone.Trim().TrimEnd('.', '!', ';').Trim()
            $line = "- $($alone.Substring(0, 1).ToUpperInvariant())$($alone.Substring(1))."
        }
        if ($shown.Add($line)) { $lines.Add($line) }
    }
    Remove-LambekToldFact -Facts $gone
    # (for the request read without the words said around it: what it forgot is said, New-LambekPlan, and so is that
    # nothing was found to forget)
    $script:ForgotNow = $true
    Set-LambekLastProof
    # (what is forgotten is said whatever happens after: what fell with it is worked out next, and what cannot be is
    # not said)
    try {
        $premises = [System.Collections.Generic.List[object]]::new()
        foreach ($entry in @(Get-LambekCategoryKnown -Language $Language)) { if ($entry.Item.Kind -notin 'believe', 'notbelieve') { $premises.Add($entry) } }
        Add-LambekCategoryAssumed -Premises $premises -Items @() -Language $Language
        $set = Get-LambekCategoryStatementSet -Premises $premises
        $keys = [string[]] @($premises | ForEach-Object { Get-LambekCategorySignature -Item $_.Item })
        $fallen = @(Get-LambekDerivationFallen -Gone $gone -Statements $set.Statements -Atoms $set.Atoms -Keys $keys)
        Add-LambekFallenLine -Lines $lines -Fallen $fallen -Data $data
    }
    catch { Write-Verbose "What fell with what was forgotten could not be worked out: $($_.Exception.Message)" }
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = @() }
}
