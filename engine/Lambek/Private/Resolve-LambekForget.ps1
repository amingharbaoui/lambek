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
        $item = Read-LambekCategoryClause -Sentence $clause -Language $language
        if (-not $item) { continue }
        return Remove-LambekCategoryTold -Item $item -Language $language -Said $clause
    }
    return $null
}

function Remove-LambekCategoryTold {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'The user asked for it in words: "forget that Rex is a dog".')]
    param(
        [pscustomobject] $Item,
        [string] $Language,
        # The sentence to forget as it was said: what is forgotten of a sentence told of several ("Rex et Max sont des
        # chiens") is said in it, as that sentence is only forgotten for one of them
        [string] $Said
    )

    # What was told that says what the sentence to forget says, the same whatever words said it, is forgotten; then what
    # was concluded from it is worked out again from what is still told, and what no longer follows is said
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $signature = Get-LambekCategorySignature -Item $Item
    $known = @(Get-LambekCategoryKnown -Language $Language)
    $gone = @($known | Where-Object { (Get-LambekCategorySignature -Item $_.Item) -ceq $signature } | ForEach-Object { $_.Fact })
    if ($gone.Count -eq 0) {
        # (a language that has learned no words for it says nothing here)
        if (-not $data['ForgotNone']) { return $null }
        $script:ForgotNow = $true
        return [pscustomobject]@{ Language = $Language; Reply = $data['ForgotNone']; Facts = @() }
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    # (a language that has learned no words for it says it understood, and names the sentences alone)
    if ($data['Forgot']) { $lines.Add($data['Forgot']) }
    elseif ($say['Noted']) { $lines.Add(($say['Noted'] -f '').Trim()) }
    $shown = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($fact in $gone) {
        $line = "- $(Format-LambekFact -Fact $fact -Language $Language -Register 'vous' -Bare)"
        if ($Said -and $fact.PSObject.Properties['Joined'] -and $fact.Joined) {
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
    if ($data['Fallen']) {
        $premises = [System.Collections.Generic.List[object]]::new()
        foreach ($entry in @(Get-LambekCategoryKnown -Language $Language)) { if ($entry.Item.Kind -notin 'believe', 'notbelieve') { $premises.Add($entry) } }
        Add-LambekCategoryAssumed -Premises $premises -Items @() -Language $Language
        $set = Get-LambekCategoryStatementSet -Premises $premises
        $keys = [string[]] @($premises | ForEach-Object { Get-LambekCategorySignature -Item $_.Item })
        $fallen = @(Get-LambekDerivationFallen -Gone $gone -Statements $set.Statements -Atoms $set.Atoms -Keys $keys)
        if ($fallen.Count -gt 0) {
            $lines.Add($data['Fallen'])
            foreach ($one in $fallen) { $lines.Add("- $($one.Sentence.Substring(0, 1).ToUpperInvariant())$($one.Sentence.Substring(1)).") }
        }
    }
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = @() }
}
