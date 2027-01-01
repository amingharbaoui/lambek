function Resolve-LambekCategoryMessage {
    param(
        [object[]] $Sentences,
        [string] $Language,
        # What is told with the question is said back first ("C'est note. Tom est un chat."), then the answer
        [switch] $Noted
    )

    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $quantified = 'all', 'no', 'some', 'somenot'
    # Nothing general, here or before: the sentences are for the rest of Lambek
    $shapes = @(foreach ($sentence in $Sentences) { (Read-LambekCategorySentence -Sentence $sentence.Text -Language $Language -Question:$sentence.Question -Shape).Kind })
    $asks = @($shapes | Where-Object { "$_".StartsWith('ask') })
    if ($asks.Count -gt 1) { return $null }
    $general = @($shapes | Where-Object { $_ -in $quantified }).Count -gt 0
    # (rules told with "si" are rules too, for what is asked after them)
    $rules = @($quantified) + @('if', 'or')
    # (a sentence with another inside it is read here, as nothing else reads it: "si Rex est un chien, Rex aboie",
    # "Alice croit que Rex est un chat", "Alice sait que Rex est un chien", "Alice croit-elle que Tom est noir ?")
    $embedded = @($shapes | Where-Object { $_ -in 'if', 'or', 'believe', 'notbelieve', 'know', 'askbelieve' }).Count -gt 0
    # (one question whether someone is something may be answered from what was told of that one alone: "Tom est-il un chat ?")
    $individual = $asks.Count -eq 1 -and $asks[0] -eq 'askis'
    # A language whose dialogue is learned has no memory of its own yet: what is told of someone is kept here, for the
    # rules told after it ("Rex ist ein Hund", then "jeder Hund ist ein Tier")
    if ((Get-LambekLexicon -Language $Language).Dialogue['Learned']) { $individual = $true }
    # (what is told in the place of something told before is about what was told, whatever rules there are)
    $correcting = @($Sentences | Where-Object { $_.PSObject.Properties['Correcting'] -and $_.Correcting }).Count -gt 0
    if ($correcting) { $individual = $true }
    # (several things told in one message, and nothing asked: each read here, as nothing else reads them together)
    $several = @($Sentences).Count -gt 1 -and $asks.Count -eq 0
    if ($several) { $individual = $true }
    # (one of several kinds said, "Rex est un chien ou un chat": read here, as nothing else reads it)
    $or = @(Get-LambekDisjunctionWord -Language $Language)
    if ($or.Count -gt 0 -and @($Sentences | Where-Object { @("$($_.Text)" -split '\s+' | Where-Object { (ConvertTo-LambekNormalizedText -Text $_) -in $or }).Count -gt 0 }).Count -gt 0) { $individual = $true }
    if ($embedded) { $individual = $true }
    # (asked of each one of a group, "aboient-ils ?": read here, where the group was kept)
    if (@($Sentences | Where-Object { $_.PSObject.Properties['Each'] -and $_.Each }).Count -gt 0) { $individual = $true }
    # (whether someone does something, when what someone does was kept here, told with other things: "Rex et Max
    # aboient", "Rex is a dog. Rex barks."; the memory holds it only as one of them)
    if ($asks.Count -eq 1 -and $asks[0] -eq 'askdoes' -and @(Get-LambekCategoryKnown -Language $Language -Shape | Where-Object { "$($_.Fact.Action)" -eq 'verb:category' -and $_.Item.Kind -in 'does', 'doesnot' }).Count -gt 0) { $individual = $true }
    # (who is something, when something was kept here as told of someone, told with other things: "Minou, Tom et Felix
    # sont mes chats"; everything told of anyone is read with it, here and in the memory)
    if ($asks.Count -eq 1 -and $asks[0] -in 'askwho', 'askwhonot' -and @(Get-LambekCategoryKnown -Language $Language -Shape | Where-Object { "$($_.Fact.Action)" -eq 'verb:category' -and $_.Item.Kind -in 'is', 'isnot' }).Count -gt 0) { $individual = $true }
    # (something told of someone whose contrary was told of that one before, "Rex est petit", then "Rex est grand": read
    # here, where the contraries learned are read, so it is said they cannot both be true)
    if (-not $individual -and $asks.Count -eq 0) {
        $contraries = @(foreach ($sentence in $Sentences) {
                foreach ($word in @([regex]::Matches("$($sentence.Text)", '\p{L}+') | ForEach-Object { ConvertTo-LambekNormalizedText -Text $_.Value })) {
                    Get-LambekContraryOf -Word "$word" -Language $Language
                }
            })
        if ($contraries.Count -gt 0 -and @(Get-LambekCategoryKnown -Language $Language | Where-Object { $_.Item.Kind -eq 'is' -and $_.Item.Individual -and $_.Item.Predicate -and @($_.Item.Predicate.Atoms | Where-Object { (Get-LambekCategoryContraryKey -Atom "$_") -in $contraries }).Count -gt 0 }).Count -gt 0) { $individual = $true }
    }
    if (-not $general -and -not $individual -and @(Get-LambekCategoryKnown -Language $Language -Shape | Where-Object { $_.Item.Kind -in $rules }).Count -eq 0) { return $null }

    # Each sentence read, with the dictionary: every one must read, or nothing is taken. A pronoun stands for one told
    # of before it, here or before
    $script:CategoryMessage = [System.Collections.Generic.List[object]]::new()
    try {
        $items = @(foreach ($sentence in $Sentences) {
                $read = Read-LambekCategorySentence -Sentence $sentence.Text -Language $Language -Question:$sentence.Question
                if (-not $read) { return $null }
                $entry = [pscustomobject]@{ Sentence = $sentence; Item = $read; Fact = $sentence }
                if (-not "$($read.Kind)".StartsWith('ask')) { $script:CategoryMessage.Add($entry) }
                $entry
            })
    }
    finally { $script:CategoryMessage = $null }
    $known = @(Get-LambekCategoryKnown -Language $Language)
    # "Alice croit-elle que Tom est noir ?": answered from what Alice believes alone
    if (@($items | Where-Object { $_.Item.Kind -eq 'askbelieve' }).Count -gt 0) { return Resolve-LambekCategoryBelief -Items $items -Known $known -Language $Language }
    # (the shape of a sentence only said what it may be: what it is read as says whether it is general)
    $general = @($items | Where-Object { $_.Item.Kind -in $quantified }).Count -gt 0
    # Without any general rule, only a question whether someone is a kind of thing ("Tom est-il un chat ?"), about someone
    # something was told of. How someone is ("Minou est-il noir ?") is left to the memory, which says what was told
    $about = $false
    $asked = @($items | Where-Object { $_.Item.Kind -eq 'askis' -and $_.Item.Individual })
    $kind = @($asked | Where-Object { @("$($_.Item.Written.Predicate)".Trim() -split '\s+')[0] -in @($data['Articles']) })
    if ($asked.Count -eq 1 -and $kind.Count -eq 1) {
        $who = $asked[0].Item.Individual.Key
        $about = @(@($known) + @($items) | Where-Object { $_.Item.Kind -in 'is', 'isnot' -and $_.Item.Individual -and $_.Item.Individual.Key -eq $who }).Count -gt 0
    }
    # (and how someone is, when what was told of that one was kept here, told with other things in one message: the
    # memory holds it only as one of them)
    if ($asked.Count -eq 1 -and -not $about) {
        $who = $asked[0].Item.Individual.Key
        $about = @($known | Where-Object { "$($_.Fact.Action)" -eq 'verb:category' -and $_.Item.Individual -and $_.Item.Individual.Key -eq $who }).Count -gt 0
    }
    # (and how someone is, when it was told with what that one is, "Minou est un chat noir", then "Minou est-il noir ?": the
    # memory holds only the whole of it)
    if ($asked.Count -eq 1 -and -not $about) {
        $who = $asked[0].Item.Individual.Key
        $wanted = @($asked[0].Item.Predicate.Atoms)
        $about = @($known | Where-Object {
                $told = $_
                $told.Item.Kind -eq 'is' -and $told.Item.Individual -and $told.Item.Individual.Key -eq $who -and $told.Item.Predicate -and @($told.Item.Predicate.Atoms).Count -gt $wanted.Count -and
                @($wanted | Where-Object { $_ -cnotin @($told.Item.Predicate.Atoms) }).Count -eq 0
            }).Count -gt 0
    }
    # (and what someone does, the same: "Rex et Max aboient", then "Rex aboie-t-il ?")
    $doing = @($items | Where-Object { $_.Item.Kind -eq 'askdoes' -and $_.Item.PSObject.Properties['Individual'] -and $_.Item.Individual })
    if ($doing.Count -eq 1 -and -not $about) {
        $who = $doing[0].Item.Individual.Key
        $about = @($known | Where-Object { "$($_.Fact.Action)" -eq 'verb:category' -and $_.Item.Kind -in 'does', 'doesnot' -and $_.Item.PSObject.Properties['Individual'] -and $_.Item.Individual -and $_.Item.Individual.Key -eq $who }).Count -gt 0
    }
    # (in a dialogue learned, about anything told before or now: a question alone, with nothing told, is not one)
    if ((Get-LambekLexicon -Language $Language).Dialogue['Learned'] -and (@($known).Count -gt 0 -or @($items | Where-Object { -not $_.Item.Kind.StartsWith('ask') }).Count -gt 0)) { $about = $true }
    # (a correction is about something only when something was told of the same one before)
    if ($correcting) {
        foreach ($entry in @($items | Where-Object { $_.Sentence.PSObject.Properties['Correcting'] -and $_.Sentence.Correcting -and $_.Item.Individual })) {
            if (@($known | Where-Object { $_.Item.Kind -in 'is', 'isnot' -and $_.Item.Individual -and $_.Item.Individual.Key -eq $entry.Item.Individual.Key }).Count -gt 0) { $about = $true }
        }
    }
    if ($several) { $about = $true }
    if ($embedded) { $about = $true }
    # (how someone is, asked of the contrary of what that one was told to be, "Rex est petit", "Rex est-il grand ?":
    # kept here, where the contraries learned are read, not by the memory, which only says what was told)
    if (-not $about -and $asked.Count -eq 1) {
        $who = $asked[0].Item.Individual.Key
        $contraries = @(foreach ($atom in @($asked[0].Item.Predicate.Atoms)) { Get-LambekContraryOf -Word (Get-LambekCategoryContraryKey -Atom "$atom") -Language $Language })
        if ($contraries.Count -gt 0) {
            $told = @(@($known) + @($items) | Where-Object { $_.Item.Kind -eq 'is' -and $_.Item.Individual -and $_.Item.Individual.Key -eq $who -and $_.Item.Predicate } | ForEach-Object { $_.Item.Predicate.Atoms | ForEach-Object { Get-LambekCategoryContraryKey -Atom "$_" } })
            if (@($told | Where-Object { "$_" -in $contraries }).Count -gt 0) { $about = $true }
        }
    }
    # (two contraries told of the same one, now or before, "Rex est petit", "Rex est grand": kept here, where the
    # contraries learned are read, so it is said they cannot both be true)
    if (-not $about) {
        $toldNow = @($items | Where-Object { $_.Item.Kind -eq 'is' -and $_.Item.Individual -and $_.Item.Predicate })
        foreach ($entry in $toldNow) {
            $contraries = @(foreach ($atom in @($entry.Item.Predicate.Atoms)) { Get-LambekContraryOf -Word (Get-LambekCategoryContraryKey -Atom "$atom") -Language $Language })
            if ($contraries.Count -eq 0) { continue }
            $same = @(@($known) + @($items) | Where-Object { $_.Item.Kind -eq 'is' -and $_.Item.Individual -and $_.Item.Individual.Key -eq $entry.Item.Individual.Key -and $_.Item.Predicate } | ForEach-Object { $_.Item.Predicate.Atoms | ForEach-Object { Get-LambekCategoryContraryKey -Atom "$_" } })
            if (@($same | Where-Object { "$_" -in $contraries }).Count -gt 0) { $about = $true }
        }
    }
    # (asked of each one of a group, "aboient-ils ?": read here, where the group was kept, as nothing else reads it)
    if (@($items | Where-Object { $_.Sentence.PSObject.Properties['Each'] -and $_.Sentence.Each }).Count -gt 0) { $about = $true }
    # (one said to be one of several kinds, "Rex est un chien ou un chat": kept here, as nothing else reads it)
    if (@($items | Where-Object { $_.Item.Predicate -and @($_.Item.Predicate.Atoms | Where-Object { "$_".StartsWith('or:') }).Count -gt 0 }).Count -gt 0) { $about = $true }
    # (who is something, when something was kept here as told of someone: "Minou, Tom et Felix sont mes chats", then
    # "qui sont mes chats ?")
    if (@($items | Where-Object { $_.Item.Kind -in 'askwho', 'askwhonot' }).Count -gt 0 -and @($known | Where-Object { "$($_.Fact.Action)" -eq 'verb:category' -and $_.Item.Kind -in 'is', 'isnot' }).Count -gt 0) { $about = $true }
    if (-not $general -and -not $about -and @($known | Where-Object { $_.Item.Kind -in $rules }).Count -eq 0) { return $null }
    # A message with no general rule is taken only when it is about what a rule told is about: "all dogs are animals"
    # was told, "Rex is a dog" and "is Rex an animal?" are for it, "my cat is called Luna" and "do I take the bus?" are
    # for the memory, which keeps what was told as it was said (and the rules told with "if")
    if (-not $general -and -not $about) {
        $ruled = [System.Collections.Generic.HashSet[string]]::new()
        foreach ($entry in @($known | Where-Object { $_.Item.Kind -in $rules })) {
            foreach ($part in $entry.Item.Subject, $entry.Item.Predicate) { if ($part) { foreach ($atom in @($part.Atoms)) { foreach ($one in (Get-LambekCategoryAtomPart -Atom "$atom")) { [void] $ruled.Add($one) } } } }
        }
        foreach ($entry in $items) {
            $atoms = @(foreach ($part in $entry.Item.Subject, $entry.Item.Predicate) { if ($part) { $part.Atoms } })
            # (what is known of the one it is about counts too: "Rex is a dog" told, "does Rex bark?" is about a dog)
            if ($entry.Item.Individual) {
                $atoms += @($known | Where-Object { $_.Item.Individual -and $_.Item.Individual.Key -eq $entry.Item.Individual.Key -and $_.Item.Predicate } | ForEach-Object { $_.Item.Predicate.Atoms })
            }
            if (@($atoms | ForEach-Object { Get-LambekCategoryAtomPart -Atom "$_" } | Where-Object { $ruled.Contains("$_") }).Count -eq 0) { return $null }
        }
    }

    # What is told in the message is kept as told
    $facts = @(foreach ($entry in $items) { if (-not $entry.Item.Kind.StartsWith('ask')) { ConvertTo-LambekCategoryFact -Sentence $entry.Sentence -Item $entry.Item -Language $Language } })
    $premises = [System.Collections.Generic.List[object]]::new()
    # (what someone believes is no premise of what is so)
    foreach ($entry in $known) { if ($entry.Item.Kind -notin 'believe', 'notbelieve') { $premises.Add($entry) } }
    $k = 0
    foreach ($entry in $items) {
        if ($entry.Item.Kind.StartsWith('ask')) { continue }
        if ($entry.Item.Kind -notin 'believe', 'notbelieve') { $premises.Add([pscustomobject]@{ Fact = $facts[$k]; Item = $entry.Item }) }
        $k++
    }
    Add-LambekCategoryAssumed -Premises $premises -Items @($items | ForEach-Object { $_.Item }) -Language $Language
    # What a correction takes back ("non, en fait Tom est un chien") no longer counts, nor anything that follows from it:
    # the answers are worked out again from what is still told. The journal keeps both, and it is said what was replaced
    $takenBack = [System.Collections.Generic.List[string]]::new()
    # (the things told that were taken back, now or below, for what was concluded from them)
    $goneFacts = [System.Collections.Generic.List[object]]::new()
    if ($correcting) {
        $gone = @(Find-LambekCategoryTakenBack -Premises $premises -Items $items -Facts $facts -Language $Language)
        foreach ($taken in $gone) { Set-LambekToldReplaced -Fact $premises[$taken.Index].Fact -By $taken.By; $goneFacts.Add($premises[$taken.Index].Fact) }
        if ($gone.Count -gt 0) {
            # (a language that has learned no words for it names the sentences alone)
            if ($data['Replaced']) { $takenBack.Add($data['Replaced']) }
            foreach ($taken in @($gone | Sort-Object Index)) { $takenBack.Add("- $(Format-LambekFact -Fact $premises[$taken.Index].Fact -Language $Language -Register 'vous' -Bare)") }
            foreach ($taken in @($gone | Sort-Object Index -Descending)) { $premises.RemoveAt($taken.Index) }
        }
        # (what someone believes, told in the place of what that one was told to believe of the same one: "en fait, Alice
        # croit que Rex est blanc" takes back "Alice croit que Rex est noir", the last such belief told; a kind takes
        # back a kind, how one is how one is, and believing takes back not believing the same)
        $articles = @($data['Articles'] | Where-Object { $_ })
        $holderOf = { param($item) $(if ($item.Holder.Individual) { "$($item.Holder.Individual.Key)" } else { ConvertTo-LambekNormalizedText -Text "$($item.Holder.Written)" }) }
        $shapeOf = { param($content) "$([bool] $content.Verb)/$(@("$($content.Written.Predicate)".Trim() -split '\s+')[0] -in $articles)" }
        $whatOf = { param($item) "$($item.Kind)|$($item.Content.Kind)|$(@($item.Content.Predicate.Atoms) -join ' ')" }
        $k = 0
        foreach ($entry in $items) {
            if ($entry.Item.Kind.StartsWith('ask')) { continue }
            $fact = $facts[$k]
            $k++
            if (-not ($entry.Sentence.PSObject.Properties['Correcting'] -and $entry.Sentence.Correcting)) { continue }
            $new = $entry.Item
            if ($new.Kind -notin 'believe', 'notbelieve' -or -not $new.Content -or -not $new.Content.Individual -or -not $new.Content.Predicate) { continue }
            $older = @($known | Where-Object {
                    $old = $_.Item
                    $_.Fact -and $old.Kind -in 'believe', 'notbelieve' -and $old.Content -and $old.Content.Individual -and $old.Content.Predicate -and
                    "$($old.Attitude)" -eq "$($new.Attitude)" -and (& $holderOf $old) -eq (& $holderOf $new) -and
                    "$($old.Content.Individual.Key)" -eq "$($new.Content.Individual.Key)" -and (& $shapeOf $old.Content) -eq (& $shapeOf $new.Content) -and
                    (& $whatOf $old) -cne (& $whatOf $new) -and -not $goneFacts.Contains($_.Fact)
                })
            if ($older.Count -eq 0) { continue }
            $last = $older[-1]
            Set-LambekToldReplaced -Fact $last.Fact -By $fact
            $goneFacts.Add($last.Fact)
            if ($takenBack.Count -eq 0 -and $data['Replaced']) { $takenBack.Add($data['Replaced']) }
            $takenBack.Add("- $(Format-LambekFact -Fact $last.Fact -Language $Language -Register 'vous' -Bare)")
        }
    }
    $set = Get-LambekCategoryStatementSet -Premises $premises
    $atoms = $set.Atoms
    $statements = $set.Statements
    # (a sentence that told several at once, "Minou et Tom sont vos chats", is said once)
    $listed = { param([int[]] $indices) @(@(foreach ($i in $indices) { if ($premises[$i].Fact) { "- $(Format-LambekFact -Fact $premises[$i].Fact -Language $Language -Register 'vous' -Bare)" } }) | Select-Object -Unique) }
    # What the dictionary says is no thing told: it is said after them, on its own, so nothing is put in the user's mouth
    $saidOf = { param($item) $item.PSObject.Properties['Circle'] -and $item.Circle }
    $contraryOf = { param($item) $item.PSObject.Properties['Contrary'] -and $item.Contrary }
    $read = {
        param([int[]] $indices)
        @(foreach ($i in $indices) {
                if ($premises[$i].Fact) { continue }
                if (& $saidOf $premises[$i].Item) { Format-LambekCategoryCircle -Circle $premises[$i].Item.Circle -Language $Language }
                elseif (& $contraryOf $premises[$i].Item) { Format-LambekComparisonContrary -Contrary $premises[$i].Item.Contrary -Language $Language }
            })
    }
    # Where each thing assumed comes from: the dictionary, by its name, or the words themselves ("le cerisier")
    $from = {
        param([int[]] $indices)
        foreach ($i in $indices) {
            if ($premises[$i].Fact) { continue }
            $item = $premises[$i].Item
            if (& $saidOf $item) { [pscustomobject]@{ Kind = 'dictionary'; Name = (Get-LambekDictionarySource -Language $Language); Id = "$($item.Circle.Under)<$($item.Circle.Above)" } }
            elseif (& $contraryOf $item) { $item.Contrary.From }
            else { [pscustomobject]@{ Kind = 'words'; Name = ''; Id = '' } }
        }
    }
    # What an answer rests on, for a "pourquoi ?" and the checker: the things told, as the reasoning read them, and
    # what the words said by themselves apart
    $proof = {
        param([int[]] $indices, [string[]] $concluded, [string] $verdict = '')
        $told = @($indices | Where-Object { $premises[$_].Fact })
        Set-LambekLastProof -Facts @($told | ForEach-Object { $premises[$_].Fact }) -Conclusion $concluded `
            -Forms @($told | ForEach-Object { "category($(Get-LambekCategorySignature -Item $premises[$_].Item))" }) `
            -Assumed @($indices | Where-Object { -not $premises[$_].Fact } | ForEach-Object { "category($(Get-LambekCategorySignature -Item $premises[$_].Item))" }) `
            -Consulted @(& $read $indices) -AssumedFrom @(& $from $indices) -Least $least -Verdict $verdict
    }
    # The fewest sentences an answer rests on, the same whatever order they were told in (what each says is its key),
    # and whether no fewer could give it
    $least = $null
    $lines = [System.Collections.Generic.List[string]]::new()

    $question = @($items | Where-Object { $_.Item.Kind.StartsWith('ask') })
    $clash = $null
    if ($question.Count -eq 0) {
        # Told: said back, and said at once when it cannot be true with what was told before
        $shape = 'Noted'
        if (-not (Test-LambekKept -What 'Told')) { $shape += 'Here' }
        # (what was told in one sentence of several names is said back once, in that sentence)
        $said = [System.Collections.Generic.List[string]]::new()
        $joined = $null
        foreach ($fact in $facts) {
            if ($fact.PSObject.Properties['Joined'] -and $fact.Joined) {
                if ($fact.Joined -eq $joined) { continue }
                $joined = $fact.Joined
            }
            $said.Add((Format-LambekFact -Fact $fact -Language $Language -Register 'vous'))
        }
        $lines.Add(($say[$shape] -f ($said -join ' ')))
        foreach ($line in $takenBack) { $lines.Add($line) }
        if (-not [LambekCategories]::Satisfiable($statements)) {
            # Naskh: what is told now and cannot be true with what was told before replaces the last thing told about
            # the same one. The general rules stay, the journal keeps both, and it is said which sentence was replaced
            $gone = Find-LambekCategoryReplaced -Premises $premises -Statements $statements -Facts $facts
            if ($null -ne $gone) {
                $goneFact = $premises[$gone].Fact
                $goneFacts.Add($goneFact)
                Set-LambekToldReplaced -Fact $goneFact -By $facts[0]
                $premises.RemoveAt($gone)
                $atoms = @{}
                $statements = [LambekCategoryStatement[]] @($premises | ForEach-Object { ConvertTo-LambekCategoryStatement -Item $_.Item -Atoms $atoms })
                # (a language that has learned no words for it names the sentence alone)
                if ($data['Replaced']) { $lines.Add($data['Replaced']) }
                $lines.Add("- $(Format-LambekFact -Fact $goneFact -Language $Language -Register 'vous' -Bare)")
            }
            elseif (-not [LambekCategories]::Satisfiable($statements)) {
                # (what cannot be true with what is told now; what could not be true before was said when it was told)
                $smallest = [int[]] @(Find-LambekCategoryNewClash -Premises $premises -Now $facts)
                if ($smallest.Count -gt 0) {
                    $lines.Add($data['Clash'])
                    foreach ($line in & $listed $smallest) { $lines.Add($line) }
                    foreach ($line in & $read $smallest) { $lines.Add($line) }
                    $clash = $smallest
                }
            }
        }
        # What someone was told to believe and not to believe, or believes and cannot all be true: said at once too
        # (not when what is told takes the place of what was told: "non, en fait Alice ne croit pas...")
        $believed = $null
        if (-not $correcting) {
            $believed = Get-LambekCategoryBeliefClash -Known $known -Items $items -Facts $facts -Language $Language
            foreach ($line in @($believed.Lines)) { $lines.Add($line) }
        }
        # What had been concluded from what was taken back and no longer follows: said, and no longer held
        if ($goneFacts.Count -gt 0) {
            $keys = [string[]] @($premises | ForEach-Object { Get-LambekCategorySignature -Item $_.Item })
            $fallen = @(Get-LambekDerivationFallen -Gone $goneFacts.ToArray() -Statements $statements -Atoms $atoms -Keys $keys)
            Add-LambekFallenLine -Lines $lines -Fallen $fallen -Data $data
        }
        # What was said cannot be true together is what a "pourquoi ?" says again: the sentences, and what the
        # dictionaries said
        $clashFacts = [System.Collections.Generic.List[object]]::new()
        $clashRead = [System.Collections.Generic.List[string]]::new()
        if ($clash) {
            foreach ($i in $clash) { if ($premises[$i].Fact -and -not $clashFacts.Contains($premises[$i].Fact)) { $clashFacts.Add($premises[$i].Fact) } }
            foreach ($line in & $read ([int[]] $clash)) { $clashRead.Add($line) }
        }
        if ($believed) {
            foreach ($fact in @($believed.Facts)) { if (-not $clashFacts.Contains($fact)) { $clashFacts.Add($fact) } }
            foreach ($line in @($believed.Read)) { $clashRead.Add($line) }
        }
        if ($clashFacts.Count -gt 0) { Set-LambekLastProof -Facts $clashFacts.ToArray() -Consulted $clashRead.ToArray() -Verdict 'both' }
        else { Set-LambekLastProof }
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }

    # Four values: what contradicts itself stays where it is. Of what the question reaches through the words and the
    # ones they share, nothing contradicts itself ("Rex est noir", "Rex n'est pas noir", then "Tom est-il gris ?"): it
    # is answered from that alone, as if the rest had not been told
    if (-not [LambekCategories]::Satisfiable($statements)) {
        $reached = @(Select-LambekCategoryReached -Premises $premises.ToArray() -Ask $question[0].Item)
        if ($reached.Count -lt $premises.Count) {
            $near = [System.Collections.Generic.List[object]]::new()
            foreach ($i in $reached) { $near.Add($premises[$i]) }
            $nearAtoms = @{}
            $nearStatements = [LambekCategoryStatement[]] @($near | ForEach-Object { ConvertTo-LambekCategoryStatement -Item $_.Item -Atoms $nearAtoms })
            if ([LambekCategories]::Satisfiable($nearStatements)) {
                $premises = $near
                $atoms = $nearAtoms
                $statements = $nearStatements
            }
        }
    }
    # What was told cannot all be true where the question reaches: nothing follows from it, neither yes nor no (both, in
    # the four values), and it is said which sentences; "pourquoi ?" says them again
    if (-not [LambekCategories]::Satisfiable($statements)) {
        $lines.Add($data['Contradiction'])
        $smallest = [LambekCategories]::Smallest($statements, $null)
        foreach ($line in & $listed $smallest) { $lines.Add($line) }
        foreach ($line in & $read $smallest) { $lines.Add($line) }
        & $proof ([int[]] $smallest) @() 'both'
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }

    $ask = $question[0].Item
    if ($Noted -and @($facts).Count -gt 0) {
        $shape = 'Noted'
        if (-not (Test-LambekKept -What 'Told')) { $shape += 'Here' }
        # (what was told in one sentence of several names is said back once, in that sentence)
        $said = [System.Collections.Generic.List[string]]::new()
        $joined = $null
        foreach ($fact in $facts) {
            if ($fact.PSObject.Properties['Joined'] -and $fact.Joined) {
                if ($fact.Joined -eq $joined) { continue }
                $joined = $fact.Joined
            }
            $said.Add((Format-LambekFact -Fact $fact -Language $Language -Register 'vous'))
        }
        $lines.Add(($say[$shape] -f ($said -join ' ')))
    }
    foreach ($line in $takenBack) { $lines.Add($line) }
    $because = {
        param([int[]] $indices)
        # (a language that has learned no words for it lists what it rests on alone)
        if ($data['Because']) { $lines.Add($data['Because']) }
        foreach ($line in & $listed $indices) { $lines.Add($line) }
        foreach ($line in & $read $indices) { $lines.Add($line) }
        & $proof $indices @()
    }

    # "waar slaapt Rex ?": every place told of what is asked done (the verb, with what it is done in opening with a word
    # its treebanks tag as a preposition, "in de tuin"), told of the one asked or of any kind, that follows for the one
    # asked, each with what it rests on; said with the words of the question ("Rex slaapt in de tuin.")
    # "wat eet Rex ?": the same, of what is done that is not a place ("vlees", not "in de tuin")
    if ($ask.Kind -in 'askwhere', 'askwhat') {
        $wantPlace = $ask.Kind -eq 'askwhere'
        $verb = "$(@($ask.Predicate.Atoms)[0])"
        $model = Get-LambekFormModel -Language $Language
        $placed = {
            param($item)
            $opening = @("$($item.Written.Object)".Trim() -split '\s+')[0].ToLowerInvariant()
            # (a word written as two, as its treebanks cut it: "im" is "in dem", "no" is "em o")
            $whole = $null
            if ($opening -and $model -and $model.Contractions -and $model.Contractions.TryGetValue($opening, [ref] $whole)) { $opening = @("$whole" -split '\s+')[0] }
            $tags = $null
            [bool] ($opening -and $model -and $model.Tags.TryGetValue($opening, [ref] $tags) -and @($tags | Where-Object { "$_" -like 'ADP|*' }).Count -gt 0)
        }
        $places = [System.Collections.Generic.List[object]]::new()
        $used = [System.Collections.Generic.SortedSet[int]]::new()
        $tried = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($premise in $premises) {
            $item = $premise.Item
            if (-not $item.Verb -or -not $item.Predicate -or @($item.Predicate.Atoms).Count -ne 1) { continue }
            $atom = "$(@($item.Predicate.Atoms)[0])"
            if (-not $atom.StartsWith("$verb>") -or -not $tried.Add($atom) -or (& $placed $item) -ne $wantPlace) { continue }
            $probe = $ask.PSObject.Copy()
            $probe.Kind = 'askdoes'
            $probe.Predicate = $item.Predicate
            $probe.Written = [pscustomobject]@{ Subject = $ask.Written.Subject; Predicate = $ask.Written.Predicate; Object = $item.Written.Object }
            $support = [LambekCategories]::Smallest($statements, (Get-LambekCategoryOpposite -Item $probe -Atoms $atoms -Individual $ask.Individual.Key))
            if ($null -eq $support) { continue }
            $places.Add($probe)
            foreach ($i in $support) { [void] $used.Add($i) }
        }
        if ($places.Count -eq 0) { Set-LambekLastProof; return [pscustomobject]@{ Language = $Language; Reply = $data['WhoUnknown']; Facts = $facts } }
        foreach ($place in $places) {
            $said = Get-LambekCategorySentence -Item $place -Shape 'is' -Language $Language
            if (-not $said) { Set-LambekLastProof; return [pscustomobject]@{ Language = $Language; Reply = $data['WhoUnknown']; Facts = $facts } }
            $lines.Add("$($said.Substring(0, 1).ToUpperInvariant())$($said.Substring(1)).")
        }
        & $because ([int[]] @($used))
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts; Settled = $true }
    }

    # "qui est noir ?": every one named that it follows of, each with what it rests on; "qui n'est pas noir ?", every
    # one named that it follows is not
    if ($ask.Kind -in 'askwho', 'askwhonot') {
        $not = $ask.Kind -eq 'askwhonot'
        $named = [System.Collections.Generic.List[object]]::new()
        foreach ($premise in $premises) {
            $one = $premise.Item.Individual
            if ($one -and @($named | Where-Object { $_.Key -eq $one.Key }).Count -eq 0) { $named.Add($one) }
        }
        $found = [System.Collections.Generic.List[object]]::new()
        $used = [System.Collections.Generic.SortedSet[int]]::new()
        foreach ($one in $named) {
            $opposite = Get-LambekCategoryOpposite -Item $ask -Atoms $atoms -Individual $one.Key -No:$not
            $support = [LambekCategories]::Smallest($statements, $opposite)
            if ($null -eq $support) { continue }
            $found.Add($one)
            foreach ($i in $support) { [void] $used.Add($i) }
        }
        if ($found.Count -eq 0) { Set-LambekLastProof; return [pscustomobject]@{ Language = $Language; Reply = $data['WhoUnknown']; Facts = $facts } }
        # (asked of more than one, "quels sont les animaux ?", "wer sind die Tiere?": the one found is named alone, as
        # what was asked cannot be said of one, "Rex est animaux")
        $many = $false
        $model = Get-LambekFormModel -Language $Language
        if ($model -and $question[0].Sentence -and $question[0].Sentence.PSObject.Properties['Text']) {
            $many = @($model.ReadText("$($question[0].Sentence.Text)") | Where-Object { -not $_.Doubt -and "$($_.Upos)" -in 'NOUN', 'ADJ', 'DET', 'AUX', 'VERB' -and "|$($_.Feats)|" -match '\|Number=Plur\|' }).Count -gt 0
        }
        if ($found.Count -eq 1 -and $many) {
            $name = Get-LambekProblemShown -Holder ([pscustomobject]@{ Key = $(if ($found[0].Key -eq 'speaker') { 'speaker' } else { "other:$($found[0].Key)" }); Written = $found[0].Written }) -Language $Language
            $lines.Add("$($name.Substring(0, 1).ToUpperInvariant())$($name.Substring(1)).")
        }
        elseif ($found.Count -eq 1) {
            $only = Get-LambekCategorySentence -Item $ask -Shape $(if ($not) { 'isnot' } else { 'is' }) -Language $Language -Subject $found[0].Written
            if ($found[0].Key -eq 'speaker') {
                $speaking = $ask.PSObject.Copy(); $speaking.Individual = $found[0]
                $only = Get-LambekCategorySentence -Item $speaking -Shape $(if ($not) { 'isnot' } else { 'is' }) -Language $Language
            }
            # (a language that learned no sentence for it names the one found alone)
            if (-not $only) { $only = Get-LambekProblemShown -Holder ([pscustomobject]@{ Key = $(if ($found[0].Key -eq 'speaker') { 'speaker' } else { "other:$($found[0].Key)" }); Written = $found[0].Written }) -Language $Language }
            $lines.Add("$($only.Substring(0, 1).ToUpperInvariant())$($only.Substring(1)).")
        }
        else {
            $names = @($found | ForEach-Object { Get-LambekProblemShown -Holder ([pscustomobject]@{ Key = $(if ($_.Key -eq 'speaker') { 'speaker' } else { "other:$($_.Key)" }); Written = $_.Written }) -Language $Language })
            # (where no word was written for it, the first word learned where English says "and": "und", "y")
            $and = $(if ($data['And']) { $data['And'] } else { @(Get-LambekConjunctionWord -Language $Language)[0] })
            $list = $(if ($and) { "$(($names[0..($names.Count - 2)]) -join ', ') $and $($names[-1])" } else { $names -join ', ' })
            $lines.Add("$($list.Substring(0, 1).ToUpperInvariant())$($list.Substring(1)).")
        }
        & $because ([int[]] @($used))
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts; Settled = $true }
    }

    $individual = ''
    if ($ask.Individual) { $individual = $ask.Individual.Key }
    $keys = [string[]] @($premises | ForEach-Object { Get-LambekCategorySignature -Item $_.Item })
    # "Rex est-il un chien ou un chat ?" asks which: when one of them follows and the other does not, the one that does
    # is said alone ("Rex est un chien."), with what it rests on; else it is asked whether either holds, as below
    $which = Resolve-LambekCategoryWhich -Ask $ask -Statements $statements -Atoms $atoms -Keys $keys -Individual $individual -Language $Language
    if ($which) {
        $least = $which.Least
        $lines.Add($which.Line)
        & $because ([int[]] $which.Support)
        & $proof ([int[]] $which.Support) @(Get-LambekCategoryConclusion -Item $which.Item -Shape 'is')
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts; Settled = $true }
    }
    $least = [LambekCategories]::Shortest($statements, (Get-LambekCategoryOpposite -Item $ask -Atoms $atoms -Individual $individual), $keys, [LambekCategories]::DefaultBudget)
    $yes = $null
    if ($least) { $yes = $least.Indices }
    $no = $null
    if ($null -eq $yes) {
        $least = [LambekCategories]::Shortest($statements, (Get-LambekCategoryOpposite -Item $ask -Atoms $atoms -Individual $individual -No), $keys, [LambekCategories]::DefaultBudget)
        if ($least) { $no = $least.Indices }
    }
    $answers = @{
        askis      = @('is', 'isnot')
        askdoes    = @('is', 'isnot')
        askall     = @('all', 'notall')
        asksome    = @('some', $null)
        asksomenot = @('somenot', 'notsomenot')
        askno      = @('no', $null)
    }
    $pair = $answers[$ask.Kind]
    # Nothing follows for sure: what holds "normalement" may say what to suppose
    if ($null -eq $yes -and $null -eq $no -and $ask.Kind -in 'askis', 'askdoes') {
        $usual = Resolve-LambekCategoryUsual -Ask $ask -Premises $premises.ToArray() -Statements $statements -Atoms $atoms -Language $Language
        if ($usual) {
            foreach ($line in $usual.Lines) { $lines.Add($line) }
            $concluded = $(if ($usual.PSObject.Properties['Shape'] -and $usual.Shape) { Get-LambekCategoryConclusion -Item $ask -Shape $usual.Shape -Usual } else { @() })
            # (rules that contradict each other conclude nothing: only what they rest on is kept)
            $forms = $(if ($usual.PSObject.Properties['Forms']) { $usual.Forms } else { @() })
            $assumed = $(if ($usual.PSObject.Properties['Assumed']) { $usual.Assumed } else { @() })
            Set-LambekLastProof -Facts $usual.Facts -Conclusion $concluded -Forms $forms -Assumed $assumed
            return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts; Settled = $true }
        }
    }
    if ($null -ne $yes -or $null -ne $no) {
        $answer = $(if ($null -ne $yes) { 'Yes' } else { 'No' })
        $shape = $(if ($null -ne $yes) { $pair[0] } else { $pair[1] })
        $sentence = $null
        if ($shape) { $sentence = Get-LambekCategorySentence -Item $ask -Shape $shape -Language $Language }
        $support = [int[]] $(if ($null -ne $yes) { $yes } else { $no })
        $concluded = @(if ($shape) { Get-LambekCategoryConclusion -Item $ask -Shape $shape })
        # Said in a sentence of its own, read back by a second Lambek; else in lines, as told
        $spoken = $null
        # (none when it rests on the dictionary alone: "tous les chats sont-ils des animaux ?")
        $toldHere = @($support | Where-Object { $premises[$_].Fact } | ForEach-Object { $premises[$_] })
        if ($sentence -and $toldHere.Count -gt 0) { $spoken = ConvertTo-LambekSpeech -Verdict $answer.ToLowerInvariant() -Conclusion $sentence -Premises $toldHere -Language $Language }
        $verdict = Get-LambekVerdict -For ($null -ne $yes) -Against ($null -ne $no)
        # (kept with what it rests on, for when one of those is taken back)
        if ($sentence -and $ask.Kind -in 'askis', 'askdoes') { Add-LambekDerivation -Item $ask -Verdict $verdict -Sentence $sentence -Facts @($support | Where-Object { $premises[$_].Fact } | ForEach-Object { $premises[$_].Fact }) }
        if ($spoken) {
            $lines.Add($spoken.Text)
            & $proof $support $concluded $verdict
            return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts; Settled = $true }
        }
        if ($sentence) {
            # (a sentence of its own after the word that answers, "Ja. Dein Hund ist schwarz.", opens with a capital)
            # (and after a colon, a word that is no name, as its treebanks write it, small: "Oui : votre chien est un berger")
            $opening = "$(("$($data[$answer])" -split '\{0\}')[0])"
            if ($opening -match '[.!?]\s*$') { $sentence = $sentence.Substring(0, 1).ToUpperInvariant() + $sentence.Substring(1) }
            elseif ($opening -match ':\s*$' -and $sentence -cmatch '^\p{Lu}\p{Ll}') {
                $model = Get-LambekFormModel -Language $Language
                $tags = $null
                $first = @($sentence -split '\s+')[0].ToLowerInvariant()
                if ($model -and $model.Tags.TryGetValue($first, [ref] $tags) -and @(@($tags) | Where-Object { "$_" -like 'PROPN|*' }).Count -eq 0 -and
                    @(@($tags) | Where-Object { "$_" -like 'DET|*' -or "$_" -like 'PRON|*' }).Count -gt 0) { $sentence = $sentence.Substring(0, 1).ToLowerInvariant() + $sentence.Substring(1) }
            }
            $lines.Add(($data[$answer] -f $sentence))
        }
        elseif ($answer -eq 'No' -and $ask.Kind -eq 'asksome') { $lines.Add($data['NoneThere']) }
        else { $lines.Add($data["$($answer)Short"]) }
        & $because $support
        if ($concluded.Count -gt 0) { & $proof $support $concluded $verdict }
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts; Settled = $true }
    }

    # Neither follows: it is said, with what was told that may look as if it did
    $sentence = Get-LambekCategorySentence -Item $ask -Shape $pair[0] -Language $Language
    if (-not $sentence) { $sentence = $question[0].Sentence.Original.TrimEnd('?').Trim() }
    $lines.Add(($data['Unknown'] -f ($say['Quote'] -f $sentence)))
    $asked = @($ask.Predicate.Atoms)
    foreach ($premise in $premises) {
        if ($premise.Item.Kind -notin 'some', 'somenot') { continue }
        if (@($premise.Item.Predicate.Atoms | Where-Object { $_ -in $asked }).Count -eq 0) { continue }
        # (said back as everything told is: "<<Certains chats sont gris>> ne dit pas lesquels")
        $said = Get-LambekFactSentence -Fact $premise.Fact -Register 'vous'
        $quoted = $(if ($said) { $say['Quote'] -f $said.Trim().TrimEnd('.') } else { $say['Quote'] -f "$($premise.Fact.Text)".Trim().TrimEnd('.') })
        $lines.Add(($data['Which'] -f $quoted))
    }
    # "certains chats sont-ils noirs ?" when all of them are, but nothing says there are any
    $exists = $null
    if ($ask.Kind -eq 'asksome') { $exists = [pscustomobject]@{ Kind = 'askall'; Subject = $ask.Subject; Predicate = $ask.Predicate } }
    if ($ask.Kind -eq 'asksomenot') { $exists = [pscustomobject]@{ Kind = 'askno'; Subject = $ask.Subject; Predicate = $ask.Predicate } }
    if ($exists -and $null -ne [LambekCategories]::Smallest($statements, (Get-LambekCategoryOpposite -Item $exists -Atoms $atoms -Individual ''))) {
        $lines.Add(($data['Exist'] -f $ask.Written.Subject))
    }
    # The question that would settle it, kept until the next message: "oui" or "non" is then its answer
    $decide = Find-LambekCategoryQuestion -Ask $ask -Premises $premises.ToArray() -Statements $statements -Atoms $atoms -Language $Language
    if ($decide) {
        foreach ($line in $decide.Lines) { $lines.Add($line) }
        Set-LambekCategoryPending -Pending ([pscustomobject]@{ Language = $Language; Question = $question[0].Sentence.Original; Yes = $decide.Yes; No = $decide.No })
    }
    Set-LambekLastProof
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
}
