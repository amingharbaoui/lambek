function Split-LambekCoordination {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        # The language the sentence is read in, when the one who asks knows it (the reader of general rules)
        [string] $Language = 'auto'
    )

    # "my sister lives in Lyon and my brother lives in Paris" is two things told, read one after the other.
    # Each side must read as a sentence; when one side lacks its subject ("...and works in Paris") it takes the
    # subject of the other, and when it lacks its verb ("my sister and my mother live in Lyon") it takes the verb
    # of the other, put in the singular. Anything else stays whole, as it was
    $request = ConvertTo-LambekRequest -Text $Text -Language $Language
    $general = $null
    $lexicon = Get-LambekLexicon -Language $request.Language
    if ($lexicon.Dialogue -and $lexicon.Dialogue['General']) { $general = $lexicon.Dialogue['General'] }
    # (the words that say both, never those that say one of them: "or", "oder", "o")
    $joining = @(Get-LambekConjunctionWord -Language $request.Language)
    if (-not $general -or $joining.Count -eq 0) { return , [string[]] @($Text) }
    # (a quantity is no thing of theirs: "j'ai 2 jours et mon frere a 3 jours" is two things told)
    $quantities = @(Get-LambekQuantityType)
    if (@($request.Entities | Where-Object { "$($_.Type)" -notin $quantities }).Count -gt 0) { return , [string[]] @($Text) }
    # "...because she works in Lyon": the second side is the reason of the first. It is marked, so the plan can link them
    $causes = (@($general['Causes']) | Where-Object { $_ } | ForEach-Object { if ($_ -match "'$") { [regex]::Escape($_) } else { [regex]::Escape($_) + '\s+' } }) -join '|'
    if ($causes) {
        $cause = [regex]::Match($Text, "(?i)\s*,?\s+(?:$causes)")
        if ($cause.Success) {
            $left = $Text.Substring(0, $cause.Index).Trim()
            $right = $Text.Substring($cause.Index + $cause.Length).Trim()
            $one = @(Split-LambekCoordination -Text $left -Language $Language)
            $two = @(Split-LambekCoordination -Text $right -Language $Language)
            $reads = {
                param([string] $clause)
                try { $asked = ConvertTo-LambekRequest -Text $clause -Language $request.Language } catch { return $false }
                $reading = Get-LambekGeneralReading -Request $asked
                return [bool] ($reading -and $reading.Kind -in 'statement', 'unresolved')
            }
            if ($left -and $right -and $one.Count -eq 1 -and $two.Count -eq 1 -and (& $reads $left) -and (& $reads $right)) {
                return , [string[]] @($left, "$([char] 1)$right")
            }
            return , [string[]] @($Text)
        }
    }
    # (a list of names, "Rex, Rudi e Bello": its commas say the word that joins the last two, before anything is cut,
    # so "Rex, Rudi" is never read as one)
    if ($request.Language -in @(Get-LambekAvailableLanguage)) { $Text = ConvertTo-LambekCategoryList -Text $Text -Language $request.Language }
    $words = (@($joining) | ForEach-Object { [regex]::Escape($_) }) -join '|'
    $match = [regex]::Match($Text, "(?i)\s*,?\s+(?:$words)\s+")
    if (-not $match.Success) { return , [string[]] @($Text) }
    $left = $Text.Substring(0, $match.Index).Trim()
    $right = $Text.Substring($match.Index + $match.Length).Trim()
    if (-not $left -or -not $right) { return , [string[]] @($Text) }

    # (a side that tells something has a verb, as the forms of the language read it: "Rex, Rudi" is two names, not a
    # sentence, whatever a dictionary makes of "Rudi")
    $forms = Get-LambekFormModel -Language $request.Language
    $read = {
        param([string] $clause)
        try { $asked = ConvertTo-LambekRequest -Text $clause -Language $request.Language } catch { return $null }
        $reading = Get-LambekGeneralReading -Request $asked
        if (-not ($reading -and $reading.Kind -in 'statement', 'unresolved')) { return $null }
        if ($forms) {
            $plain = @([regex]::Matches($clause, '[\p{L}\p{N}]+') | ForEach-Object Value)
            # (read so in the sentence, or seen so by its treebanks: "works" after "Paul" is a verb, whatever the tagger read)
            $verbal = @($forms.Read([string[]] $plain) | Where-Object { "$($_.Upos)" -in 'VERB', 'AUX' }).Count -gt 0
            if (-not $verbal) {
                foreach ($word in $plain) {
                    $tags = $null
                    if ($forms.Tags.TryGetValue($word.ToLowerInvariant(), [ref] $tags) -and @($tags | Where-Object { "$_" -like 'VERB|*' -or "$_" -like 'AUX|*' }).Count -gt 0) { $verbal = $true; break }
                }
            }
            if ($plain.Count -gt 0 -and -not $verbal) { return $null }
        }
        return $reading
    }
    $first = & $read $left
    $second = & $read $right
    if ($first -and $second) { $more = Split-LambekCoordination -Text $right -Language $Language; return , [string[]] (@($left) + $more) }

    # The first side reads and the second does not: it lacks what the first side has
    if ($first -and -not $second -and $first.Kind -eq 'statement') {
        # "I like tea and coffee", "j'ai vecu a Lyon et a Paris": the second side takes the place of what ends the first
        $values = @($first.Roles.Values)
        if ($values.Count -gt 0) {
            $last = "$($values[-1])"
            if ($last -and $left.EndsWith($last, [System.StringComparison]::OrdinalIgnoreCase)) {
                # what ends the first side, with the word of place before it or without ("in Lyon and in Paris")
                $head = $left.Substring(0, $left.Length - $last.Length).TrimEnd()
                $cut = [regex]::Match($head, '^(.*\S)\s+\S+$')
                # (without it first: "a habite a Lyon et a Paris" is not "a habite a a Paris")
                $keys = (@($first.Roles.Keys) | Sort-Object) -join '|'
                foreach ($start in @(if ($cut.Success) { $cut.Groups[1].Value }) + @($head)) {
                    $joined = "$start $right"
                    # ("tea and coffee and milk": what follows may be a list itself)
                    $more = Split-LambekCoordination -Text $joined -Language $Language
                    $same = @($more | Where-Object {
                            $again = & $read $_
                            $again -and $again.Verb -eq $first.Verb -and ((@($again.Roles.Keys) | Sort-Object) -join '|') -eq $keys
                        }).Count -eq $more.Count
                    if ($same) { return , [string[]] (@($left) + $more) }
                }
            }
        }
        # "...and works in Paris": the subject of the first side, said as it was
        $subject = $null
        if ($first.Agent -eq 'speaker') { $subject = @($general['Speakers'])[0] }
        elseif ($first.Name) { $subject = $first.Name }
        if ($subject) {
            $joined = "$subject $right"
            # (je + a vowel is j')
            if ($subject -eq 'je' -and $right -match '^[aeiouyh\u00E0-\u00FF]') { $joined = "j'$right" }
            if (& $read $joined) { $more = Split-LambekCoordination -Text $joined -Language $Language; return , [string[]] (@($left) + $more) }
        }
    }

    # "my sister and my mother live in Lyon": the verb and what follows it, for each one, in the singular
    if (-not $first -and $second -and $second.Kind -eq 'statement' -and $second.Name) {
        $rest = $null
        if ($right.StartsWith($second.Name, [System.StringComparison]::OrdinalIgnoreCase)) { $rest = $right.Substring($second.Name.Length).Trim() }
        if ($rest) {
            $one = Get-LambekSingular -Text $rest -Language $request.Language
            $clauses = @("$left $one", "$($second.Name) $one")
            if ((& $read $clauses[0]) -and (& $read $clauses[1])) { return , [string[]] $clauses }
        }
    }
    # "Rex, Max et Tom sont des chiens" (the commas read as "et": "Rex et Max et Tom ..."): the first side does not
    # read, the second is itself several who share the verb; the first goes with the first of them as two would
    # ("Rex et Max sont des chiens": "Rex est des chiens"), then with each of the others ("Max", "Tom")
    if (-not $first) {
        [string[]] $several = Split-LambekCoordination -Text $right -Language $Language
        if ($several.Count -ge 2) {
            $names = @($right -split '\s+')
            $own = @($several[0] -split '\s+')
            # (the first of them, as it opens both the second side and its own part)
            # (what they share as the second side says it, "are dogs", or as its first part says it, "is dogs")
            if ($names.Count -gt 0 -and $own.Count -gt 1 -and $own[0] -ceq $names[0] -and $names.Count -ge $own.Count) {
                $join = $match.Value.Trim().TrimStart(',').Trim()
                foreach ($shared in @((@($names | Select-Object -Last ($own.Count - 1)) -join ' '), (@($own | Select-Object -Skip 1) -join ' '))) {
                    [string[]] $pair = Split-LambekCoordination -Text "$left $join $($names[0]) $shared" -Language $Language
                    if ($pair.Count -eq 2 -and $pair[1] -ceq $several[0]) { return , [string[]] (@($pair[0]) + $several) }
                }
            }
        }
    }
    # "Rex en Max zijn honden": neither side reads, the verb in the plural ("zijn" is also "his"). When, said in the
    # singular after the name that opens the second side, both sides read ("Rex is honden", "Max is honden"), each name
    # takes the verb and what follows it as they were said ("Rex zijn honden", "Max zijn honden")
    if (-not $first -and -not $second) {
        $parts = @($right -split '\s+')
        for ($take = 1; $take -le [math]::Min(2, $parts.Count - 1); $take++) {
            $subject = $parts[0..($take - 1)] -join ' '
            $rest = $parts[$take..($parts.Count - 1)] -join ' '
            $one = Get-LambekSingular -Text $rest -Language $request.Language -Before $subject
            if ($one -ceq $rest) { continue }
            $readings = @("$left $one", "$subject $one" | ForEach-Object { & $read $_ })
            if (@($readings | Where-Object { $_ -and $_.Kind -eq 'statement' }).Count -eq 2) { return , [string[]] @("$left $rest", "$subject $rest") }
        }
    }
    # "I like tea, coffee and milk": the commas of a list are read as "and"
    if ($Text.Contains(',')) {
        $listed = [regex]::Replace($Text, '\s*,\s*', " $($match.Value.Trim().TrimStart(',').Trim()) ")
        $more = Split-LambekCoordination -Text $listed -Language $Language
        if ($more.Count -gt 1) { return , [string[]] $more }
    }
    return , [string[]] @($Text)
}

function Get-LambekSingular {
    # (what comes before the verb, read with it for the verb to be read in its place: "zijn" after a name is "are")
    param([string] $Text, [string] $Language, [string] $Before)

    # (a word that says not before the verb, as the forms model reads it or as learned, is kept as it is, the verb after it said in
    # the singular: "non abbaiano" -> "non abbaia", "n'aboient pas" -> "n'aboie pas")
    $negation = [regex]::Match($Text, "^(?<word>\p{L}+)(?<cut>['\u2019])?(?<space>\s+)?(?=\p{L})")
    if ($negation.Success -and ($negation.Groups['cut'].Success -or $negation.Groups['space'].Success)) {
        $model = Get-LambekFormModel -Language $Language
        $said = $negation.Groups['word'].Value + $negation.Groups['cut'].Value
        $read = @()
        if ($model) { $read = @($model.Read([string[]] @($said))) }
        # (or the word learned for "not", General.Not, where the treebank does not mark it: "non", "nao")
        $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
        $not = @($(if ($dialogue -and $dialogue['General']) { @($dialogue['General']['Not']) | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" } }))
        if (($read.Count -eq 1 -and "|$($read[0].Feats)|" -match '\|Polarity=Neg\|') -or (ConvertTo-LambekNormalizedText -Text $negation.Groups['word'].Value) -in $not) {
            $rest = $Text.Substring($negation.Length)
            $one = Get-LambekSingular -Text $rest -Language $Language -Before $Before
            if ($one -cne $rest) { return $Text.Substring(0, $negation.Length) + $one }
            return $Text
        }
    }
    # The first word of the predicate, a verb in the plural, said in the singular: "live" -> "lives", "habitent" -> "habite"
    $match = [regex]::Match($Text, '^\p{L}+')
    if (-not $match.Success) { return $Text }
    $verb = $match.Value
    $plain = ConvertTo-LambekNormalizedText -Text $verb
    $singular = $null
    if ($Language -eq 'en') {
        $irregular = @{ are = 'is'; were = 'was'; have = 'has'; do = 'does'; go = 'goes' }
        if ($irregular.ContainsKey($plain)) { $singular = $irregular[$plain] }
        elseif ($plain -match '(s|sh|ch|x|z|o)$') { $singular = "$($verb)es" }
        elseif ($plain -match '[^aeiou]y$') { $singular = $verb.Substring(0, $verb.Length - 1) + 'ies' }
        else { $singular = "$($verb)s" }
    }
    else {
        # The dictionary conjugates: the same verb, the same tense, third person singular
        $dictionary = Get-LambekDictionary -Language $Language
        if ($dictionary) {
            foreach ($lemma in @($dictionary.Lemmas($plain, $Language) | Where-Object { $_.Pos -eq 'v' -or $_.Pos -like 'aux*' })) {
                $tag = "$($lemma.Tag)"
                $mood = @('P', 'I', 'F', 'C', 'J', 'S', 'T' | Where-Object { $tag.Contains($_) } | Select-Object -First 1)
                $mood = $(if ($mood.Count -gt 0) { $mood[0] } else { $null })
                if (-not $mood -or $tag -notmatch '3p') { continue }
                $forms = @($dictionary.Forms($lemma.Lemma, $Language, $lemma.Pos, "$($mood)3s"))
                if ($forms.Count -gt 0) { $singular = $forms[0]; break }
            }
        }
    }
    # (or, read after what comes before it, the forms its treebanks wrote: the same lemma, the same features, but one)
    if (-not $singular -and $Before -and $Language -ne 'en') {
        $model = Get-LambekFormModel -Language $Language
        if ($model) {
            $reading = @(@($model.ReadText("$Before $Text".Trim())) | Where-Object { "$($_.Form)" -ieq $verb } | Select-Object -First 1)
            $reading = $(if ($reading.Count -gt 0) { $reading[0] } else { $null })
            $upos = $(if ($reading) { "$($reading.Upos)" } else { '' })
            $feats = $(if ($reading) { "$($reading.Feats)" } else { '' })
            $lemma = $(if ($reading) { "$($reading.Lemma)" } else { '' })
            # (read otherwise after a name the tagger never met, "Omar zijn" as "Omar's": the reading its treebanks saw
            # most for it as a verb of several, when there is one)
            if ($reading -and $upos -notin 'AUX', 'VERB') {
                $tags = $null
                if ($model.Tags.TryGetValue($verb.ToLowerInvariant(), [ref] $tags)) {
                    $verbal = @($tags | Where-Object { ("$_" -like 'AUX|*' -or "$_" -like 'VERB|*') -and "|$_|" -match '\|Number=Plur\|' } | Select-Object -First 1)
                    if ($verbal.Count -gt 0) {
                        $upos = $verbal[0].Substring(0, $verbal[0].IndexOf('|'))
                        $feats = $verbal[0].Substring($verbal[0].IndexOf('|') + 1)
                        $lemma = $model.LemmaFor($verb.ToLowerInvariant(), $verbal[0])
                    }
                }
            }
            if ($reading -and $upos -in 'AUX', 'VERB' -and $feats -match '(^|\|)Number=Plur(\||$)') {
                $said = @($model.Inflect("$lemma", "$upos", ($feats -replace 'Number=Plur', 'Number=Sing')))
                if ($said.Count -gt 0 -and $said[0]) { $singular = "$($said[0])" }
            }
        }
    }
    if (-not $singular) { return $Text }
    return $singular + $Text.Substring($verb.Length)
}
