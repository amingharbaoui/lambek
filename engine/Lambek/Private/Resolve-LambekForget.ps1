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
