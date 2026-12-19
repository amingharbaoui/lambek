function Read-LambekCategorySentence {
    param(
        [string] $Sentence,
        [string] $Language,
        # A question ends with its mark; a sentence without one that only reads as a question is one too
        [switch] $Question,
        # The sentence is said by Lambek: "vous" is the user
        [switch] $Listener,
        # Only the shape: what kind of sentence it is, without the dictionary
        [switch] $Shape,
        # The sentence is read as it is, without looking for "normalement" in it
        [switch] $Strict,
        # The sentence is imagined: "Tweety etait un pingouin", "est-ce que Tweety serait gris"
        [switch] $Imagined
    )

    $words = Get-LambekCategoryVocabulary -Language $Language
    if (-not $words) { return $null }
    # (said by Lambek, in a language that learned no sentences of its own for it: read as the user would say it, "eres un
    # estudiante" as "soy un estudiante"; nothing when it cannot be turned back)
    if ($Listener -and @($words.Listener).Count -eq 0) {
        $back = ConvertTo-LambekOtherSideLearned -Text $Sentence -Language $Language -Back
        if (-not $back) { return $null }
        $back = $(if ($back -ne $Sentence) { $back.TrimEnd('.') } else { $back })
        return Read-LambekCategorySentence -Sentence $back -Language $Language -Question:$Question -Shape:$Shape -Strict:$Strict -Imagined:$Imagined
    }
    # "normalement, les oiseaux volent", "la plupart des oiseaux volent": a rule about every one that holds unless
    # something told says otherwise. It must read as such a rule once the word is taken out
    if (-not $Question -and -not $Strict) {
        $usual = @(Get-LambekCategoryUsual -Sentence $Sentence -Language $Language)
        if ($usual.Count -gt 0) {
            foreach ($rest in $usual) {
                $read = Read-LambekCategorySentence -Sentence $rest -Language $Language -Listener:$Listener -Shape:$Shape -Strict
                if (-not $read -or $read.Kind -notin 'all', 'no') { continue }
                $read | Add-Member -NotePropertyName Default -NotePropertyValue $true -Force
                return $read
            }
            return $null
        }
    }
    $lists = @()
    if (-not $Question) {
        if ($Listener) { $lists += , @($words.Listener) }
        if ($Imagined) { $lists += , @($words.Imagined) }
        $lists += , @($words.Statements)
    }
    if ($Imagined) { $lists += , @($words.Wondered) }
    $lists += , @($words.Questions)
    # Read first by the tags of its words and the words of logic learned, the same in every language that has them
    # ("tous les appareils ont un capteur", "mon telephone a-t-il un capteur"); then by the patterns of the language
    if (-not $Listener -and -not $Imagined) {
        # (asked where, by the word learned where English says "where", first: "waar slaapt Rex", "dove dorme Rex". The
        # rest is read as asked whether it is done, "slaapt Rex", and the places told of it are looked for, askwhere)
        if ($Question) {
            $whereWords = @((Get-LambekLexicon -Language $Language).Dialogue['AskWhere'] | Where-Object { $_ })
            $parts = @($Sentence.Trim() -split '\s+' | Where-Object { $_ })
            if ($whereWords.Count -gt 0 -and $parts.Count -gt 2 -and (ConvertTo-LambekNormalizedText -Text ($parts[0] -replace '^\p{P}+', '')) -in $whereWords) {
                $whether = Read-LambekCategoryTagged -Sentence ($parts[1..($parts.Count - 1)] -join ' ') -Language $Language -Question -Shape:$Shape
                if ($whether -and $whether.Kind -eq 'askdoes' -and ($Shape -or ($whether.Individual -and $whether.Verb -and @($whether.Predicate.Atoms).Count -eq 1 -and "$(@($whether.Predicate.Atoms)[0])" -notmatch '>'))) {
                    $whether.Kind = 'askwhere'
                    return $whether
                }
                return $null
            }
            # (asked what, by the word learned where English says "what", first, then a verb: "wat eet Rex", "cosa
            # mangia Rex"; what was told done with that verb is looked for, askwhat. "Was ist ein Hund" reads on as
            # it did)
            $whatWords = @((Get-LambekLexicon -Language $Language).Dialogue['AskWhat'] | Where-Object { $_ })
            if ($whatWords.Count -gt 0 -and $parts.Count -gt 2 -and (ConvertTo-LambekNormalizedText -Text ($parts[0] -replace '^\p{P}+', '')) -in $whatWords) {
                $whether = Read-LambekCategoryTagged -Sentence ($parts[1..($parts.Count - 1)] -join ' ') -Language $Language -Question
                if ($whether -and $whether.Kind -eq 'askdoes' -and $whether.Individual -and $whether.Verb -and @($whether.Predicate.Atoms).Count -eq 1 -and "$(@($whether.Predicate.Atoms)[0])" -notmatch '>') {
                    if ($Shape) { return [pscustomobject]@{ Kind = 'askwhat' } }
                    $whether.Kind = 'askwhat'
                    return $whether
                }
            }
        }
        # (a sentence with another inside it first: "si Rex est un chien, Rex aboie", "Alice croit que Rex est un chat")
        $embedded = Read-LambekCategoryEmbedded -Sentence $Sentence -Language $Language -Question:$Question -Shape:$Shape
        if ($embedded) { return $embedded }
        $tagged = Read-LambekCategoryTagged -Sentence $Sentence -Language $Language -Question:$Question -Shape:$Shape
        if ($tagged) { return $tagged }
    }
    # (what a pattern read as done is read so only when its verb can be one: a word the model of the language never saw
    # as a verb and its dictionary never gives as one is none, "du" of "tout nouvel e mail du patron", which is "de le".
    # The verb is the one the reading kept, not the word the pattern first took: "Votre soeur habite" is read from
    # "soeur" taken first)
    $model = Get-LambekFormModel -Language $Language
    $canBeVerb = {
        param([string] $Word)
        if (-not $model) { return $true }
        $word = $Word.ToLowerInvariant()
        $tags = $null
        if ($model.Tags.TryGetValue($word, [ref] $tags) -and @($tags | Where-Object { "$_" -match '^(VERB|AUX)\|' }).Count -gt 0) { return $true }
        $entries = $null
        if ($model.Lexicon -and $model.Lexicon.TryGet($word, [ref] $entries) -and @($entries | Where-Object { "$($_.Upos)" -in 'VERB', 'AUX' }).Count -gt 0) { return $true }
        # (a word never seen at all may be a verb: only one seen, and never as a verb, is none)
        return -not ($null -ne $tags -or $null -ne $entries)
    }
    foreach ($list in $lists) {
        foreach ($rule in $list) {
            $match = $rule.Regex.Match($Sentence)
            if (-not $match.Success) { continue }
            if ($Shape) { return [pscustomobject]@{ Kind = $rule.Kind } }
            $read = ConvertTo-LambekCategoryItem -Kind $rule.Kind -Match $match -Language $Language -Listener:$Listener -Member:$rule.Member
            if ($read -and $read.PSObject.Properties['Verb'] -and $read.Verb -and $read.PSObject.Properties['Written'] -and $read.Written) {
                $said = @([regex]::Matches("$($read.Written.Predicate)", '\p{L}+') | ForEach-Object Value)
                if ($said.Count -gt 0 -and @($said | Where-Object { & $canBeVerb $_ }).Count -eq 0) { continue }
            }
            if ($read) { return $read }
        }
    }
    return $null
}
