function Resolve-LambekFactQuery {
    # A question about the world made of several facts read in Wikidata, each one said with where it was read:
    #   "Mozart est-il ne avant Beethoven ?", "who was born first, Mozart or Beethoven?": two dates compared
    #   "quelle est la ville la plus peuplee du Japon ?": the most (or least) of a kind of things, in a place
    #   "ou est ne l'auteur de Germinal ?", "quelle est la capitale du pays le plus peuple d'Europe ?": a thing named
    #   by what it is (the author of a book, the most populous country of a continent), then the question about it
    # Every word is read, as for one fact; a word left over and nothing is said. Only what is surely known is said: the
    # most of a kind, when the things kept are surely all those that could be the most (the cities of 100 000 people
    # or more hold the most populous one, not the least populous one: Query.Superlatives says which)
    param([string] $Plain, [bool] $Asked, [string[]] $Languages)

    $base = Get-LambekFactBase
    $all = @($Plain -split ' ' | Where-Object { $_ })
    $script:FactReads = [System.Collections.Generic.List[object]]::new()
    # What the user told about a name of the question comes first: then the conversation answers, not Wikidata
    $told = @((Get-LambekTold).ToArray() | ForEach-Object { " $([LambekFacts]::Plain("$($_.Text)")) " })
    if ($told.Count -gt 0) {
        foreach ($mention in @($base.Find($Plain))) {
            if ($mention.Name.Length -lt 3) { continue }
            if (@($told | Where-Object { $_.Contains(" $($mention.Name) ") }).Count -gt 0) { return $null }
        }
    }
    foreach ($language in $Languages) {
        $facts = (Get-LambekLexicon -Language $language).Facts
        if (-not $facts.Contains('Query')) { continue }
        $words = @(Get-LambekFactQuestionWord -Words $all -Facts $facts)
        if ($words.Count -eq 0) { continue }

        $counted = Resolve-LambekFactCount -Words $words -Language $language -Facts $facts
        if ($counted) { return $counted }
        $compared = Resolve-LambekFactCompare -Words $words -Asked $Asked -Language $language -Facts $facts
        if ($compared) { return $compared }
        $both = Resolve-LambekFactBoth -Words $words -Language $language -Facts $facts
        if ($both) { return $both }

        # A thing named by what it is, somewhere in the question
        for ($at = 0; $at -lt $words.Count; $at++) {
            $phrase = Read-LambekFactNoun -Words $words -At $at -Language $language -Facts $facts -Depth 0
            if (-not $phrase) { continue }
            $before = @($(if ($at -gt 0) { $words[0..($at - 1)] }))
            $after = @($(if ($phrase.End -lt $words.Count) { $words[$phrase.End..($words.Count - 1)] }))
            # The question is that thing itself: "quelle est la capitale du pays le plus peuple d'Europe ?"
            if (Test-LambekFactAround -Words (@($before) + @($after)) -Facts $facts -Asked $Asked) {
                return [pscustomobject]@{ Language = $language; Reply = (@($phrase.Lines) -join "`n"); Fact = $phrase.Fact }
            }
            # Else a question about it: "ou est ne [l'auteur de Germinal] ?", read with its name in its place
            $name = [LambekFacts]::Plain($phrase.Thing.Label($language))
            $rewritten = (@($before) + @($name) + @($after)) -join ' '
            $read = Resolve-LambekFactReading -Plain $rewritten -Asked $Asked -Languages @($language) -PinName $name -Pin $phrase.Thing
            if (-not $read) { return $null }
            # ("pourquoi ?": every fact read, the one about the thing found last)
            $last = Get-LambekLastProof
            if ($last) { Set-LambekLastProof -Read (@($script:FactReads) + @($last.Read)) }
            return [pscustomobject]@{ Language = $language; Reply = ((@($phrase.Lines) + @($read.Reply)) -join "`n"); Fact = $read.Fact }
        }
    }
    return $null
}
