function ConvertTo-LambekCategoryTerm {
    param(
        [string] $Text,
        [string] $Language,
        # Said without its article ("chats" in "tous les chats")
        [switch] $Bare,

        # What a verb is done to ("le lait", "de lait" after "ne... pas")
        [switch] $Object,

        # The lemmas the words were read with in their sentence, for a word the dictionary does not know out of it
        [hashtable] $Lemmas,

        # One of several kinds may be said, joined by the word that says one of them ("un chien ou un chat")
        [switch] $Alternatives
    )

    # A kind of things, as the properties it puts together: "un chat noir de ma soeur" is chat, noir and "de ma soeur".
    # Every word must be one the dictionary knows as a noun or an adjective, each taken in its base form ("noires" is
    # "noir"), and none a small word of the language; what follows "de" is one property, whose it is said the same
    # from either side ("ma soeur", "votre soeur")
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $lexicon = Get-LambekLexicon -Language $Language
    $general = $lexicon.Dialogue['General']
    # One of several kinds ("un chien ou un chat", "noirs ou blancs"): each read as a kind, kept as one property
    # "or:chat;chien" that the clauses read as one or the other (ConvertTo-LambekCategoryClause); a reader that does not
    # know it takes it for a property of its own, and so concludes nothing from it
    $or = @(Get-LambekDisjunctionWord -Language $Language)
    $words = @($Text.Trim() -split '\s+' | Where-Object { $_ })
    if ($or.Count -gt 0 -and @($words | Where-Object { (ConvertTo-LambekNormalizedText -Text $_) -in $or }).Count -gt 0) {
        if (-not $Alternatives) { return $null }
        $parts = [System.Collections.Generic.List[string]]::new()
        $part = [System.Collections.Generic.List[string]]::new()
        foreach ($word in $words) {
            if ((ConvertTo-LambekNormalizedText -Text $word) -in $or) { $parts.Add(($part -join ' ')); $part.Clear() } else { $part.Add($word) }
        }
        $parts.Add(($part -join ' '))
        $each = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($said in $parts) {
            if (-not $said) { return $null }
            $term = ConvertTo-LambekCategoryTerm -Text $said -Language $Language -Bare:$Bare -Object:$Object -Lemmas $Lemmas
            if (-not $term -or @($term.Atoms | Where-Object { "$_" -match '[;&]' -or "$_".StartsWith('or:') }).Count -gt 0) { return $null }
            [void] $each.Add((@($term.Atoms | Sort-Object) -join '&'))
        }
        if ($each.Count -lt 2) { return $null }
        return [pscustomobject]@{ Atoms = @("or:$(@($each) -join ';')") }
    }
    # A kind said with what those of it do or are, after a pronoun that says which ("personne qui a le droit de vivre
    # en Europe", "chats that are black"): the kind before it, and what is said after it, together. The pronoun is the
    # one the tags of the language read as relative (PronType=Rel) and a verb follows it, so that it is the one doing
    # ("que Paul aime" is not read); what follows is read as a sentence about anyone would be
    $relative = Split-LambekCategoryRelative -Text $Text -Language $Language
    if ($relative) {
        $head = ConvertTo-LambekCategoryTerm -Text $relative.Head -Language $Language -Bare:$Bare -Object:$Object -Lemmas $Lemmas
        if (-not $head) { return $null }
        $clause = Read-LambekCategorySentence -Sentence "$($relative.Someone) $($relative.Clause)" -Language $Language
        if (-not $clause -or $clause.Kind -notin 'is', 'does' -or -not $clause.Predicate) { return $null }
        $together = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($atom in @($head.Atoms) + @($clause.Predicate.Atoms)) { [void] $together.Add("$atom") }
        return [pscustomobject]@{ Atoms = @($together) }
    }
    $tokens = @(Get-LambekCategoryToken -Text $Text)
    $articles = @($data['Articles'])
    if ($Object) { $articles = @($data['ObjectArticles']) }
    $article = $(if (@($articles).Count -gt 0) { "$(@($articles)[0])" } else { '' })
    if (-not $Bare -and $tokens.Count -gt 0 -and $tokens[0] -in $articles) { $article = $tokens[0]; $tokens = @($tokens | Select-Object -Skip 1) }
    # (an object may be said with two such small words, as "de la" in "de la viande": "some of the" said in one)
    if ($Object -and -not $Bare -and $tokens.Count -gt 1 -and $tokens[0] -in $articles) { $article = $tokens[0]; $tokens = @($tokens | Select-Object -Skip 1) }
    # (and the article a language puts before an adjective in the plural: "de" in "de grands tenors", where "des"
    # goes before the noun alone. Read so by the tags of the words in context, or the article the language was learned
    # to say after a negation, which is the same word ("n'a pas de poils"); only before an adjective in the plural,
    # "de Paris" keeps its "de")
    if (-not $Bare -and $tokens.Count -ge 3 -and $tokens[0] -notin $articles) {
        $forms = Get-LambekFormModel -Language $Language
        if ($forms) {
            $next = @($forms.Read([string[]] @($tokens)))
            $logic = Get-LambekLogicWord -Language $Language
            $tagged = $next.Count -gt 0 -and "$($next[0].Upos)" -eq 'DET' -and "|$($next[0].Feats)|" -match '\|PronType=Art\|'
            $negated = $logic -and $logic.Negated -and (ConvertTo-LambekNormalizedText -Text "$($logic.Negated)") -eq $tokens[0]
            $leading = $next.Count -eq $tokens.Count -and ($tagged -or $negated)
            if ($leading -and "$($next[1].Upos)" -eq 'ADJ' -and "|$($next[1].Feats)|" -match '\|Number=Plur\|') { $article = $tokens[0]; $tokens = @($tokens | Select-Object -Skip 1) }
        }
    }
    if ($tokens.Count -eq 0) { return $null }
    $of = -1
    for ($i = 1; $i -lt $tokens.Count; $i++) { if ($tokens[$i] -in @($data['Of'])) { $of = $i; break } }
    $head = @($tokens)
    $complement = @()
    if ($of -gt 0) { $head = @($tokens[0..($of - 1)]); $complement = @($tokens | Select-Object -Skip ($of + 1)) }
    if ($head.Count -gt 4) { return $null }
    $atoms = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    # (a language whose dialogue Lambek learned reads every sentence by its tags: each word is the lemma its forms model
    # read it with, the same in a rule and in a question, before any dictionary's; "gatos" is "gato" as "gato" is)
    $learned = [bool] $lexicon.Dialogue['Learned']
    $lemmaOf = [System.Collections.Generic.List[string]]::new()
    foreach ($token in $head) {
        if ($lexicon.StopWords.Contains($token)) { return $null }
        $lemma = $null
        if ($learned -and $Lemmas -and $Lemmas.ContainsKey($token)) { $lemma = $Lemmas[$token] }
        if (-not $lemma) { $lemma = Get-LambekCategoryLemma -Word $token -Language $Language }
        if (-not $lemma -and $Lemmas -and $Lemmas.ContainsKey($token)) { $lemma = $Lemmas[$token] }
        if (-not $lemma) { return $null }
        [void] $atoms.Add($lemma)
        $lemmaOf.Add($lemma)
    }
    # An adjective said with a noun says how one is for that kind of thing, not for any thing: "une grande souris" is a
    # souris, and grande, but for a souris; it is no "grand animal". The adjective is kept with its noun ("grand/souris")
    # as well as alone, so "grande" and "souris" follow from it and "grand animal" does not. Which word is the noun is
    # read by the tags of the forms model of the language; when it does not say one noun and adjectives, as before
    if ($head.Count -ge 2) {
        $model = Get-LambekFormModel -Language $Language
        if ($model) {
            # (read after an article, as a noun is said: alone, "insecte" may read as an adjective)
            $tags = @($model.Read([string[]] (@($article | Where-Object { $_ }) + @($head))) | ForEach-Object { "$($_.Upos)" })
            if ($article) { $tags = @($tags | Select-Object -Skip 1) }
            $nouns = @(for ($i = 0; $i -lt $tags.Count; $i++) { if ($tags[$i] -eq 'NOUN') { $i } })
            $adjectives = @(for ($i = 0; $i -lt $tags.Count; $i++) { if ($tags[$i] -eq 'ADJ') { $i } })
            # A noun said next to another only says which one of its kind it is: "a taxi driver" is a driver and no taxi, "un
            # camion poubelle" a camion and no poubelle. It is kept with the noun it goes with, never alone. The one it is a kind
            # of is the first where the language says one of a kind by gender, as its adjectives follow, else the last; where
            # that is not known, neither is kept alone (a word the dictionary also gives as an adjective is left as it is)
            $book = Get-LambekDictionary -Language $Language
            $kinds = @(for ($i = 0; $i -lt $tags.Count; $i++) {
                    $pos = @($(if ($book) { $book.Lemmas($head[$i], $Language) }) | ForEach-Object { $_.Pos })
                    if ($tags[$i] -in 'NOUN', 'ADJ' -and 'n' -in $pos -and 'a' -notin $pos) { $i }
                })
            if ($kinds.Count -ge 1 -and @(@($kinds) + @($nouns) | Select-Object -Unique).Count -ge 2 -and $nouns.Count + $adjectives.Count -eq $head.Count) {
                $named = @(@($kinds) + @($nouns) | Sort-Object -Unique)
                $indefinite = $data['Indefinite']
                $main = $(if (-not $indefinite -or -not $indefinite['m']) { -1 } elseif ($indefinite['f'] -ne $indefinite['m']) { $named[0] } else { $named[-1] })
                $beside = @($kinds | Where-Object { $_ -ne $main })
                if ($beside.Count -gt 0) {
                    foreach ($i in $beside) { [void] $atoms.Remove($lemmaOf[$i]) }
                    [void] $atoms.Add("$(@($beside | ForEach-Object { $lemmaOf[$_] }) -join '+')/$(if ($main -ge 0) { $lemmaOf[$main] } else { 'kind' })")
                }
            }
            if ($nouns.Count -eq 1 -and $adjectives.Count -ge 1 -and $nouns.Count + $adjectives.Count -eq $head.Count) {
                $noun = $lemmaOf[$nouns[0]]
                foreach ($i in $adjectives) { if ($lemmaOf[$i] -cne $noun) { [void] $atoms.Add("$($lemmaOf[$i])/$noun") } }
                # An adjective that takes away what the noun says, said before it: "un ancien etudiant" is no etudiant,
                # "a fake diamond" no diamond (after the noun, "les grecs anciens" are grecs). Only the adjective with
                # its noun is kept
                $taking = @($data['Privative'] | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
                $before = @($adjectives | Where-Object { $_ -lt $nouns[0] -and (ConvertTo-LambekNormalizedText -Text $lemmaOf[$_]) -in $taking })
                if ($before.Count -gt 0) {
                    [void] $atoms.Remove($noun)
                    foreach ($i in $before) { [void] $atoms.Remove($lemmaOf[$i]) }
                }
            }
        }
    }
    if ($of -gt 0) {
        $whose = @(foreach ($token in $complement) {
                if ($token -in @($general['Owners'])) { '@' }
                elseif ($token -notin @($data['Definite'])) { $token }
            })
        # (whose it is, and of whom: "de ma soeur", never "de ma" alone)
        if (@($whose | Where-Object { $_ -ne '@' }).Count -eq 0 -or $whose.Count -gt 4) { return $null }
        [void] $atoms.Add("of:$($whose -join ' ')")
    }
    return [pscustomobject]@{ Atoms = @($atoms) }
}
