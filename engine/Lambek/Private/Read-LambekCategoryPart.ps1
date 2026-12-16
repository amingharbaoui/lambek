function Read-LambekCategoryPart {
    param([string] $Kind, [hashtable] $Values, [string] $Language, [switch] $Listener, [switch] $Member)

    $item = [pscustomobject]@{
        Kind       = $Kind
        Member     = [bool] $Member
        Default    = $false
        Quantifier = ''
        Subject    = $null
        Individual = $null
        Predicate  = $null
        Verb       = $false
        Written    = [pscustomobject]@{ Subject = ''; Predicate = ''; Object = '' }
    }
    if ($Values.ContainsKey('q')) { $item.Quantifier = ConvertTo-LambekNormalizedText -Text $Values['q'] }
    if ($Values.ContainsKey('s')) {
        $item.Subject = ConvertTo-LambekCategoryTerm -Text $Values['s'] -Language $Language -Bare -Lemmas $Values['lemmas']
        if (-not $item.Subject) { return $null }
        $item.Written.Subject = $Values['s'].Trim()
    }
    if ($Values.ContainsKey('n')) {
        $item.Individual = ConvertTo-LambekCategoryIndividual -Text $Values['n'] -Language $Language -Listener:$Listener -Lemmas $Values['lemmas']
        $item.Written.Subject = $Values['n'].Trim()
        # (asked of "il", "he", or told of it after the one it stands for in the same message: the one it stands for,
        # said by its name)
        if (-not $item.Individual -and (($Values.ContainsKey('asked') -and $Values['asked']) -or $null -ne $script:CategoryMessage)) {
            $item.Individual = Resolve-LambekCategoryPronoun -Text $Values['n'] -Language $Language -Verb $(if ($Values.ContainsKey('v')) { "$($Values['v'])" } else { '' })
            if ($item.Individual) {
                $item.Written.Subject = "$($item.Individual.Written)"
                $item | Add-Member -NotePropertyName Pronoun -NotePropertyValue $Values['n'].Trim()
            }
        }
        if (-not $item.Individual) { return $null }
    }
    if ($Values.ContainsKey('p')) {
        # (one of several kinds, "un chien ou un chat", only where it is said to be so: what is said not to be one of
        # several, "n'est pas noir ou blanc", may say not either or not both, and is left as it is)
        $either = $Kind -in 'is', 'all', 'some', 'askis', 'askall', 'asksome'
        $item.Predicate = ConvertTo-LambekCategoryTerm -Text $Values['p'] -Language $Language -Lemmas $Values['lemmas'] -Alternatives:$either
        if (-not $item.Predicate) { $item.Predicate = ConvertTo-LambekCategoryOpaque -Text $Values['p'] -Language $Language -Predicate }
        if (-not $item.Predicate) { return $null }
        $item.Written.Predicate = $Values['p'].Trim()
    }
    elseif ($Values.ContainsKey('v')) {
        # (the lemma the forms model read the verb with in its sentence, when the sentence was read by its tags)
        $lemma = $(if ($Values.ContainsKey('lemma')) { ConvertTo-LambekNormalizedText -Text $Values['lemma'] } else { Get-LambekCategoryLemma -Word (ConvertTo-LambekNormalizedText -Text $Values['v']) -Language $Language -Verb })
        if (-not $lemma) { return $null }
        # "aiment le lait": the verb and what it is done to are one thing said ("aimer le lait"), whatever the article
        $atom = "v:$lemma"
        if ($Values.ContainsKey('o') -and $Values['o']) {
            $object = ConvertTo-LambekCategoryTerm -Text $Values['o'] -Language $Language -Object -Lemmas $Values['lemmas']
            if (-not $object) { $object = ConvertTo-LambekCategoryOpaque -Text $Values['o'] -Language $Language }
            if (-not $object) { return $null }
            $atom += ">$($object.Atoms -join '+')"
            $item.Written.Object = " $($Values['o'].Trim())"
        }
        $item.Predicate = [pscustomobject]@{ Atoms = @($atom) }
        $item.Verb = $true
        $item.Written.Predicate = $Values['v'].Trim()
    }
    # A question about who has no one named; anything else is about someone or about a kind of things
    if (-not $item.Predicate -or ($Kind -notin 'askwho', 'askwhonot' -and -not $item.Subject -and -not $item.Individual)) { return $null }
    # A plural said of a kind with no word of how many ("les chats aiment le lait", "cats like milk") is said of the kind,
    # not of every one: it holds "normalement", unless something told says otherwise. Only "tous", "aucun" and their
    # like say every one
    if ($Kind -in 'all', 'no' -and $item.Subject) {
        $articles = @((Get-LambekCategoryVocabulary -Language $Language).Data['Articles'] | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
        if (-not $item.Quantifier -or $item.Quantifier -in $articles) { $item.Default = $true }
    }
    return $item
}
