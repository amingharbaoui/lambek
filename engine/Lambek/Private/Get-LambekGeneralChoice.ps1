function Get-LambekGeneralChoice {
    param(
        [pscustomobject] $Request,
        [System.Collections.Generic.List[object]] $Typed,
        [int[]] $Choice,
        [hashtable] $Kinds,
        [hashtable] $Lemmas,
        [System.Collections.IDictionary] $General,

        # The words for the one who speaks
        [string[]] $First = @(),

        # The sentence asks whether
        [switch] $Whether,

        # The sentence is a question
        [switch] $Question
    )

    # One reading of the sentence: who, the verb, what, where
    $dictionary = Get-LambekSentenceReading -Text "$($Request.Original)" -Language $Request.Language
    $typedAs = $Request
    $tokens = @($Request.Tokens)


    # The reading chosen, reduced once more to know which types cancel which
    $simple = [System.Collections.Generic.List[object]]::new()
    $owner = [System.Collections.Generic.List[int]]::new()
    $chosen = @{}
    for ($w = 0; $w -lt $typed.Count; $w++) {
        $chosen[$w] = $typed[$w].Candidates[$choice[$w]]
        foreach ($part in ConvertFrom-LambekType -Type $chosen[$w]) { $simple.Add($part); $owner.Add($w) }
    }
    $reduction = Invoke-LambekReduction -SimpleTypes $simple.ToArray()
    $partner = @{}
    foreach ($pair in $reduction.Pairs) { $partner[[int] $pair.Left] = [int] $pair.Right; $partner[[int] $pair.Right] = [int] $pair.Left }

    # One verb only: the word that makes the sentence
    $verbs = @(for ($w = 0; $w -lt $typed.Count; $w++) { if ($chosen[$w] -in 'n^r s', 'n^r s n^l', 's n^l', 's n^l n^l') { $w } })
    if ($verbs.Count -ne 1) { return $null }
    $verb = $verbs[0]
    # A verb right after the verb that helps it is its participle ("a achete", "est parti"): "est content" is never
    # "est" helping "content" read as a form of "conter"
    # (in the languages whose dictionary says which forms are participles)
    if ($General['Participles'] -and $verb -gt 0 -and $chosen[$verb - 1] -eq 'n^r n' -and $Kinds[$typed[$verb - 1].Position] -eq 'auxiliary') {
        $forms = @($dictionary.Lemmas($typed[$verb].Word, $Request.Language) | Where-Object { $_.Pos -eq 'v' })
        if ($forms.Count -gt 0 -and @($forms | Where-Object { "$($_.Tag)" -cmatch 'K' }).Count -eq 0) { return $null }
    }

    # The words of a noun phrase: from one n, every word that hangs on it (its article, its adjective), but no auxiliary
    $phrase = {
        param([int] $at)
        $seen = [System.Collections.Generic.SortedSet[int]]::new()
        $todo = [System.Collections.Generic.Queue[int]]::new()
        $todo.Enqueue($at)
        $guard = 0
        while ($todo.Count -gt 0 -and $guard++ -lt 64) {
            $index = $todo.Dequeue()
            $word = $owner[$index]
            if ($kinds[$typed[$word].Position] -ne 'auxiliary') { [void] $seen.Add($typed[$word].Position) }
            for ($x = 0; $x -lt $simple.Count; $x++) {
                if ($owner[$x] -ne $word -or $x -eq $index -or $simple[$x].Base -ne 'n' -or $simple[$x].Order -eq 0) { continue }
                if ($partner.ContainsKey($x) -and $simple[$partner[$x]].Order -eq 0) { $todo.Enqueue($partner[$x]) }
            }
        }
        return @($seen)
    }
    $slot = {
        param([int] $word, [int] $order)
        for ($x = 0; $x -lt $simple.Count; $x++) { if ($owner[$x] -eq $word -and $simple[$x].Base -eq 'n' -and $simple[$x].Order -eq $order) { return $x } }
        return -1
    }
    $said = { param($positions) Get-LambekWritten -Request $typedAs -Words @($positions | ForEach-Object { $tokens[$_] }) }

    # Who: the n the verb takes on its left
    # (after the verb in a question: the n it takes last is its subject, the one before is what it asks for)
    $asked = $null
    $resolved = $null
    $subject = & $slot $verb 1
    $after = @(for ($x = 0; $x -lt $simple.Count; $x++) { if ($owner[$x] -eq $verb -and $simple[$x].Base -eq 'n' -and $simple[$x].Order -eq -1) { $x } })
    $turned = $chosen[$verb] -in 's n^l', 's n^l n^l'
    if ($turned) { $subject = $after[-1] }
    if ($subject -lt 0 -or -not $partner.ContainsKey($subject)) { return $null }
    $who = @(& $phrase $partner[$subject])
    if ($who.Count -eq 0) { return $null }
    # A subject is "I", a name, or a noun with its article: "answers small talk" has none, and is no sentence
    # (the first word of a sentence has a capital whatever it is: there, a name is a word no dictionary knows,
    # or a noun in the singular standing alone, which only a name can do: "Lyon is...", never "Files left...")
    $named = @($who | Where-Object {
            $written = Get-LambekWritten -Request $typedAs -Words @($tokens[$_])
            $known = @($dictionary.Lemmas($tokens[$_], $Request.Language))
            # ("Paris" is also the plural of "pari": a noun that is its own lemma, and nothing but a noun, is enough;
            # so is a single word, when one of its readings is a noun that is its own lemma: "Marie" is also "marie",
            # but a word alone before the verb, with a capital and no article, can only be a name)
            $token = $tokens[$_]
            $itself = @($known | Where-Object { $_.Lemma -eq $token -and ($who.Count -eq 1 -or $_.Pos -eq 'n') }).Count -gt 0
            $alone = $itself -and ($who.Count -eq 1 -or @($known | Where-Object { $_.Pos -ne 'n' }).Count -eq 0)
            $written -cmatch '^\p{Lu}' -and ($_ -gt 0 -or $known.Count -eq 0 -or $alone)
        }).Count -eq $who.Count
    $article = @($who | Where-Object { $tokens[$_] -in @($general['Determiners']) }).Count -gt 0
    $single = $who.Count -eq 1 -and ($tokens[$who[0]] -in $First -or $kinds[$who[0]] -eq 'what' -or $tokens[$who[0]] -in @($general['Pronouns']))
    if (-not ($named -or $article -or $single)) { return $null }
    $agent = 'other'
    $name = & $said $who
    if ($who.Count -eq 1 -and $kinds[$who[0]] -eq 'what') { $asked = 'agent'; $agent = $null; $name = $null }
    elseif ($who.Count -eq 1 -and $tokens[$who[0]] -in $First) { $agent = 'speaker'; $name = $null }
    elseif (@($who | Where-Object { $tokens[$_] -in @($general['Addressee']) -and -not ($who.Count -gt 1 -and $kinds[$_] -ne 'pronoun' -and $tokens[$_] -in @($general['Determiners'])) }).Count -gt 0) { return $null }
    # "elle", "he": the one it stands for, as it was told; nobody when the conversation does not say who
    elseif ($who.Count -eq 1 -and $tokens[$who[0]] -in @($general['Pronouns'])) {
        $pronoun = $tokens[$who[0]]
        # "il pleut", "it is raining": the pronoun stands for nobody, the sentence is about the weather or the time
        # (asked, the verb comes first: "is it raining", "pleut-il")
        # ("il ne pleut pas": the words of negation are not part of it)
        $rest = " $(@($tokens | Select-Object -Skip ($who[0] + 1) | Where-Object { $_ -notin @($General['Negations']) }) -join ' ') "
        $turnedRest = $rest
        if ($who[0] -gt 0) { $turnedRest = " $($tokens[$who[0] - 1])$rest" }
        $impersonal = @(@($general['Impersonal']) | Where-Object {
                $weather = " $(ConvertTo-LambekNormalizedText -Text $_) "
                $_ -and ($rest.StartsWith($weather) -or $turnedRest.StartsWith($weather))
            }).Count -gt 0
        # (in a question, "it" is too often about nothing told: "what time is it")
        if (-not $impersonal -and $Question -and "$($general['PronounFeatures'][$pronoun])" -match 'thing') { return $null }
        if ($impersonal) { $name = Get-LambekWritten -Request $typedAs -Words @($pronoun) }
        else {
            $name = Get-LambekReferent -Pronoun $pronoun -Language $Request.Language -Verb "$($lemmas[$typed[$verb].Position])"
            # Read, but about nobody known: it is said, so the user can say who
            if (-not $name) { return [pscustomobject]@{ Kind = 'unresolved'; Pronoun = Get-LambekWritten -Request $typedAs -Words @($pronoun) } }
            $resolved = [pscustomobject]@{ Pronoun = Get-LambekWritten -Request $typedAs -Words @($pronoun); Antecedent = $name }
        }
    }

    # A pronoun anywhere else is not read yet
    $elsewhere = @(for ($w = 0; $w -lt $typed.Count; $w++) { if ($typed[$w].Position -notin $who -and $typed[$w].Word -in $pronouns) { $w } })
    if ($elsewhere.Count -gt 0) { return $null }

    # What: the n the verb takes on its right, then each place or other complement a preposition brings
    $roles = [ordered]@{}
    $shown = @{}
    $object = & $slot $verb -1
    if ($turned) { $object = -1; if ($after.Count -eq 2) { $object = $after[0] } }
    if ($object -ge 0 -and $partner.ContainsKey($object)) {
        $target = $partner[$object]
        if ($kinds[$typed[$owner[$target]].Position] -eq 'what') { $asked = 'object' }
        else { $roles['object'] = & $said @(& $phrase $target) }
    }
    for ($w = 0; $w -lt $typed.Count; $w++) {
        if ($kinds[$typed[$w].Position] -ne 'preposition' -and $chosen[$w] -notin 's^r s n^l', 's s^l n^l') { continue }
        $takes = & $slot $w -1
        if ($takes -lt 0 -or -not $partner.ContainsKey($takes)) { continue }
        $key = $typed[$w].Word
        # The same word of place twice ("in Lyon and in Paris") cannot be kept as one: the sentence is not read
        if ($roles.Contains($key)) { return $null }
        $roles[$key] = & $said @(& $phrase $partner[$takes])
        $shown[$key] = Get-LambekWritten -Request $typedAs -Words @($key)
    }
    if (@($typed | Where-Object { $kinds[$_.Position] -eq 'where' }).Count -gt 0) { $asked = 'place' }
    if (-not $asked -and $Whether) { $asked = 'whether' }
    # (a verb alone is a sentence about the weather, "il pleut", or about someone said plainly: "je travaille",
    # "ma soeur dort", "Paul sleeps"; "answers small talk" is none)
    # (said plainly: its subject first, and no word that asks: "what is the weather" tells nothing)
    $plainly = ($agent -eq 'speaker' -or $article -or $named) -and -not $turned -and @($typed | Where-Object { $kinds[$_.Position] -in 'what', 'where' }).Count -eq 0
    if (-not $asked -and $roles.Count -eq 0 -and -not $plainly -and -not ($agent -eq 'other' -and $name -and $name -in @($general['Pronouns']))) { return $null }

    # Said back in its plainest form: the verb as the dictionary gives it, then what and where ("live in Lyon")
    $lemma = "$($lemmas[$typed[$verb].Position])"
    $what = @($lemma) + @(foreach ($key in $roles.Keys) { if ($key -eq 'object') { $roles[$key] } else { "$($shown[$key]) $($roles[$key])" } })

    [pscustomobject]@{
        Kind  = $(if ($asked) { 'question' } else { 'statement' })
        What  = ($what -join ' ')
        Verb  = $lemma
        Agent = $agent
        Name  = $name
        Roles = $roles
        Asked = $asked
        Helper = ($typed[$verb].Word -in @($general['Auxiliaries']))
        Resolved = $resolved
        Types = (@(for ($w = 0; $w -lt $typed.Count; $w++) { "$($typed[$w].Word):[$($chosen[$w])]" }) -join '  ')
    }
}
