function Resolve-LambekCategory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # General rules told in words, and what follows from them, exactly:
    #   "tous les chats de ma soeur sont noirs", "Minou est un chat de ma soeur", "Minou est-il noir ?" -> yes, and why;
    #   "aucun chien n'est un chat", "Rex est un chien", "Rex est-il un chat ?" -> no, and why;
    #   "certains chats sont gris", "Tom est un chat", "Tom est-il gris ?" -> it cannot be concluded: "certains" says not which.
    # Every sentence of the message must read as one of these, or nothing is taken. What is told is kept as told; what
    # is asked is answered yes, no, or that it cannot be known, never guessed (see Category.cs)
    if ($Text -notmatch '\p{L}') { return $null }
    # (the names said together in this message, none yet: Split-LambekCategoryCoordination)
    $script:JoinedNames = $null
    # The answer to the question Lambek asked when it could not conclude: "oui" tells what the question asked,
    # and the question that could not be answered is answered again. Anything else said, the question is dropped
    $pending = Get-LambekCategoryPending
    if ($pending) {
        Set-LambekCategoryPending -Pending $null
        $answer = Test-LambekCategoryAnswer -Text $Text -Language $pending.Language
        if ($answer) {
            $told = $(if ($answer -eq 'yes') { $pending.Yes } else { $pending.No })
            $sentences = @(Split-LambekCategorySentence -Text "$told. $($pending.Question)" -Language $pending.Language)
            $result = Resolve-LambekCategoryMessage -Sentences $sentences -Language $pending.Language -Noted
            if ($result) { return $result }
        }
    }
    # (an order said with its verb last tells nothing: "den Dienst spooler starten")
    if ($Text.Length -le 2000 -and (Test-LambekClosingOrder -Request (ConvertTo-LambekRequest -Text $Text))) { return $null }
    $detected = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms -Letters
    # (the languages general rules were told in come first, after the one the message reads as when rules were told
    # in it: "Rex abbaia?" after "tutti i cani abbaiano" is Italian, whatever its few words alone say)
    # (and a language whose dialogue was learned, where what was told of someone is kept for the rules: "Rex e grande?"
    # after "Rex e un cane. Lui e grande." is Italian, whatever "grande" says in Portuguese)
    $kept = { param($l) @(Get-LambekCategoryKnown -Language $l -Shape | Where-Object { $_.Item.Kind -in 'all', 'no', 'some', 'somenot', 'if', 'or' -or ((Get-LambekLexicon -Language $l).Dialogue['Learned'] -and "$($_.Fact.Action)" -eq 'verb:category') }).Count -gt 0 }
    $told = @(Get-LambekAvailableLanguage | Sort-Object | Where-Object { $_ -ne $detected -and (& $kept $_) })
    $own = & $kept $detected
    # (but a language only told in in another conversation, kept in the memory, comes first only when this one is not
    # in the language the message reads as: "Rex is small" in a chat in English, after rules told in Dutch in another
    # chat, whose texts also have "small")
    $here = @((Get-LambekTold).ToArray())
    $toldHere = @($told | Where-Object { $one = $_; @($here | Where-Object { "$($_.Language)" -eq $one }).Count -gt 0 })
    $agreed = $script:LanguageHint -and $script:LanguageHint -eq $detected
    if ($agreed -and $toldHere.Count -eq 0) { $own = $true }
    $languages = $(if ($own -or $told.Count -eq 0) { @($detected) + $told } else { $told + @($detected) })
    $languages = @($languages) + @(Get-LambekAvailableLanguage | Where-Object { $_ -notin $languages } | Sort-Object)
    $keeping = @($told)
    # (a language other than the one the message reads as takes it only when it knows each of its words: "Rex is een
    # hond" after rules told in English is Dutch, and never read as "Rex is" an "een hond")
    $plainWords = @(([regex]::Matches($Text, '\p{L}+') | ForEach-Object { $_.Value }) | Where-Object { $_ -cnotmatch '^\p{Lu}' -and $_.Length -ge 2 } | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique)
    $ordered = $null
    foreach ($language in $languages) {
        $words = Get-LambekCategoryVocabulary -Language $language
        if (-not $words) { continue }
        if ($language -ne $detected -and @($plainWords | Where-Object { -not (Test-LambekKnownWord -Word $_ -Languages @($language)) }).Count -gt 0) { continue }
        # (and never an order, when the router is sure of it in the language the message reads as: "Crie uma pasta", create a
        # folder in Portuguese, is nothing told of a "Crie" in Spanish, whatever was told in Spanish before)
        if ($language -ne $detected) {
            if ($null -eq $ordered) { $ordered = (Get-LambekRoute -Text $Text -Language $detected).Act -eq 'Order' }
            if ($ordered) { continue }
        }
        $sentences = @(Split-LambekCategorySentence -Text $Text -Language $language)
        if ($sentences.Count -eq 0) { continue }
        # Two names told together ("Rex en Max zijn honden"), in the language the message reads as: a sentence that
        # does not read whole is told name by name, when each part reads (Split-LambekCoordination)
        if ($language -eq $detected) { $sentences = @(Split-LambekCategoryCoordination -Sentences $sentences -Language $language) }
        # "ils", "they" for the ones told of together ("Rex et Max sont des chiens. Ils aboient."), and a question of
        # two named at once ("Rex et Max aboient-ils ?"): asked of each, each answered
        if ($language -eq $detected -or $language -in $keeping) { $sentences = @(Expand-LambekCategoryGroup -Sentences $sentences -Language $language) }
        $each = @($sentences | Where-Object { $_.PSObject.Properties['Each'] -and $_.Each })
        if ($each.Count -ge 2 -and [object]::ReferenceEquals($each[-1], $sentences[-1]) -and @($sentences | Where-Object { $_.Question }).Count -eq $each.Count) {
            $told = @($sentences | Where-Object { -not $_.Question })
            $answers = @(foreach ($one in $each) { Resolve-LambekCategoryMessage -Sentences (@($told) + @($one)) -Language $language })
            if ($answers.Count -eq $each.Count -and @($answers | Where-Object { -not $_ }).Count -eq 0) {
                return [pscustomobject]@{ Language = $language; Reply = (Join-LambekCategoryEach -Replies @($answers | ForEach-Object { "$($_.Reply)" }) -Each $each); Facts = $answers[0].Facts }
            }
            continue
        }
        # A question of two things at once ("tous les chats sont-ils noirs et gentils ?"): each asked, each answered
        $asked = @($sentences | Where-Object { $_.Question })
        $joins = @(Get-LambekConjunctionWord -Language $language | ForEach-Object { [regex]::Escape("$_") })
        if ($asked.Count -eq 1 -and $joins.Count -gt 0 -and [object]::ReferenceEquals($asked[0], $sentences[-1])) {
            $both = @(Split-LambekCategoryBoth -Text $asked[0].Text -Language $language -Joins $joins -Question)
            if ($both.Count -eq 2) {
                $told = @($sentences | Select-Object -SkipLast 1)
                $answers = @(foreach ($one in $both) {
                        $question = [pscustomobject]@{ Original = "$one ?"; Text = $one; Question = $true; Correcting = $false }
                        Resolve-LambekCategoryMessage -Sentences (@($told) + @($question)) -Language $language
                    })
                if ($answers.Count -eq 2 -and $answers[0] -and $answers[1]) {
                    return [pscustomobject]@{ Language = $language; Reply = "$($answers[0].Reply)`n$($answers[1].Reply)"; Facts = $answers[0].Facts }
                }
            }
        }
        # A quick look first, with the shapes of the sentences only
        $shapes = @(foreach ($sentence in $sentences) {
                $shape = Read-LambekCategorySentence -Sentence $sentence.Text -Language $language -Question:$sentence.Question -Shape
                if (-not $shape) { break }
                $shape
            })
        if ($shapes.Count -ne $sentences.Count) { continue }
        # (what is told just after the question asked is the answer to it, said in full: the question is answered again)
        if ($pending -and $language -eq $pending.Language -and @($sentences | Where-Object { $_.Question }).Count -eq 0) {
            $again = @(Split-LambekCategorySentence -Text $pending.Question -Language $language)
            $result = Resolve-LambekCategoryMessage -Sentences (@($sentences) + @($again)) -Language $language -Noted
            # (what does not settle it is only told: the question still waits for its answer)
            if (-not $result -or ($result.PSObject.Properties['Settled'] -and $result.Settled)) { return $result }
        }
        # (a language rules were told in that reads the shapes but not the message gives way to the others: "All dogs
        # bark." after "Tous les chiens aboient." is read in English, not given up in French)
        $result = Resolve-LambekCategoryMessage -Sentences $sentences -Language $language
        if ($result -or $language -eq $detected) { return $result }
    }
    return $null
}
