function Resolve-LambekStateQuestion {
    # "quels services tournent ?", "est-ce que nginx tourne ?", "il reste combien de place ?": a question about what an
    # action of a pack shows (Asks, in the pack) is answered by showing it, with the values the question gives. Every word
    # is read first: the small words of the language, the thing shown, a value of the action, a word the pack says asks of
    # it, and at most one name. A word left over and nothing is shown, but for one verb not known: the state is then shown
    # of every thing, and no filter is made up. Nothing here ever changes anything: only actions that read have Asks
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    if ($Text.Length -gt 120 -or $Text -match '[\\/]') { return $null }
    $actions = @(foreach ($pack in $script:Packs.Values) { foreach ($action in $pack.Actions) { if ($action['Asks']) { [pscustomobject]@{ Pack = $pack; Action = $action } } } })
    if ($actions.Count -eq 0) { return $null }
    $language = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text
    $lexicon = Get-LambekLexicon -Language $language
    $model = Get-LambekFormModel -Language $language
    if (-not $model) { return $null }

    # Its words, each with what it may be: as written, by its lemma, by the base form the packs know it by
    # (joined to its verb by a hyphen, a pronoun is read apart: "reste-t-il")
    $apart = $Text -replace '(?<=\p{L})-(?:\p{L}-)?(?=\p{L}+(?:\W|$))', ' '
    $read = @($model.ReadText($apart) | Where-Object { "$($_.Upos)" -notin 'PUNCT', 'SYM' })
    if ($read.Count -eq 0) { return $null }
    $plain = @($read | ForEach-Object { (ConvertTo-LambekNormalizedText -Text "$($_.Form)").Trim("'", [char] 0x2019) })
    $spaced = " $($plain -join ' ') "
    $howMany = @($lexicon.HowMany | Where-Object { $_ -and $spaced.Contains(" $_ ") })
    if (-not $Text.TrimEnd().EndsWith('?') -and $howMany.Count -eq 0 -and $plain[0] -notin @($lexicon.Interrogatives)) { return $null }
    if (@($plain | Where-Object { $_ -in @($lexicon.Negations) -or $_ -in @($lexicon.Exclusions) }).Count -gt 0) { return $null }

    $small = [System.Collections.Generic.HashSet[string]]::new([string[]] @(@($lexicon.Interrogatives) + @($howMany | ForEach-Object { $_ -split ' ' })), [StringComparer]::Ordinal)
    $dictionary = Get-LambekDictionary -Language $language
    $english = Get-LambekDictionary -Language en
    if (-not $dictionary) { return $null }
    $tokens = @(for ($i = 0; $i -lt $read.Count; $i++) {
            if (-not $plain[$i] -or $small.Contains($plain[$i]) -or "|$($read[$i].Feats)|" -match '\|PronType=Int\|') { continue }
            $lemma = ConvertTo-LambekNormalizedText -Text "$($read[$i].Lemma)"
            $base = @(ConvertTo-LambekBaseForm -Tokens @($plain[$i]) -Language $language)[0]
            # (every lemma of the dictionary it may be a form of: "tourne", of "tourner", however the tagger read it)
            $lemmas = @($dictionary.Lemmas("$($read[$i].Form)".ToLowerInvariant(), $language))
            $kinds = @(@(switch ("$($read[$i].Upos)") { 'VERB' { 'v' } 'AUX' { 'v' } 'ADJ' { 'a' } }) + @($lemmas | ForEach-Object { "$($_.Pos)" } | Where-Object { $_ -in 'v', 'a' }) | Select-Object -Unique)
            $all = @(@($plain[$i], $base, $lemma) + @($lemma -split '_') + @($lemmas | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$($_.Lemma)" }) | Where-Object { $_ } | Select-Object -Unique)
            [pscustomobject]@{ Form = "$($read[$i].Form)"; Plain = $plain[$i]; Upos = "$($read[$i].Upos)"; Names = $all; Kinds = $kinds }
        })

    foreach ($entry in $actions) {
        $words = $entry.Pack.Words[$language]
        if (-not $words) { continue }
        $gloss = $entry.Pack.Gloss[$language]
        $asks = $entry.Action.Asks
        # The type of the things it shows, and the words of the language for them
        $type = "$($asks['Type'])"
        $things = @($words.Keys | Where-Object { @($words[$_]) -ccontains $type })
        $values = [ordered]@{}
        $names = [System.Collections.Generic.List[object]]::new()
        $verbs = [System.Collections.Generic.List[object]]::new()
        $thing = $false
        $hinted = $false
        $left = 0
        foreach ($token in $tokens) {
            $also = @($token.Names) + @(if ($gloss) { $token.Names | Where-Object { $gloss.ContainsKey($_) } | ForEach-Object { "$($gloss[$_])" } })
            # The thing itself
            if (@($token.Names | Where-Object { $_ -in $things }).Count -gt 0) { $thing = $true; continue }
            # A value of the action ("arretes", "memoire")
            $valued = $false
            foreach ($parameter in @($entry.Action.Parameters | Where-Object { $_.ContainsKey('Words') })) {
                $key = @($also | Where-Object { $parameter.Words.ContainsKey($_) }) | Select-Object -First 1
                if ($key) {
                    # (two different values said for one thing: not read here)
                    if ($values.Contains($parameter.Name) -and $values[$parameter.Name] -ne $parameter.Words[$key]) { $left += 2 }
                    $values[$parameter.Name] = $parameter.Words[$key]
                    $valued = $true
                }
            }
            if ($valued) { $hinted = $true; continue }
            # A word that asks of it: as the pack says it, or by a meaning it shares with it ("fonctionner": function)
            $meanings = @(foreach ($kind in $token.Kinds) { foreach ($name in $token.Names) { $dictionary.Senses($name, $language, $kind) } })
            $ask = $null
            foreach ($key in $asks.Words.Keys) {
                if ($key -in $also -or ($meanings.Count -gt 0 -and @($token.Kinds | ForEach-Object { $english.Senses($key, 'en', $_) } | Where-Object { $_ -in $meanings }).Count -gt 0)) { $ask = $key; break }
            }
            if ($ask) {
                $hinted = $true
                if ($asks.Words[$ask] -is [System.Collections.IDictionary]) { foreach ($name in $asks.Words[$ask].Keys) { $values[$name] = $asks.Words[$ask][$name] } }
                elseif ("$($asks.Words[$ask])" -eq 'thing') { $thing = $true }
                continue
            }
            # A small word of the language
            if ($lexicon.StopWords.Contains($token.Plain) -or $token.Upos -in 'DET', 'PRON', 'AUX', 'ADP', 'CCONJ', 'SCONJ', 'PART') { continue }
            # A word of no language Lambek knows may be a name ("nginx")
            $meant = @(foreach ($name in $token.Names) { foreach ($kind in 'n', 'v', 'a') { if (@($dictionary.Senses($name, $language, $kind)).Count -gt 0) { $name } } })
            $known = $model.Knows($token.Form) -or $meant.Count -gt 0 -or @($token.Names | Where-Object { Test-LambekPackThing -Word $_ -Language $language }).Count -gt 0
            if ($known) {
                if ($token.Upos -eq 'VERB') { $verbs.Add($token) } else { $left++ }
            }
            else { $names.Add($token) }
        }
        $named = @($entry.Action.Parameters | Where-Object { $_.Name -eq 'Name' }).Count -gt 0
        if ($left -gt 0 -or $names.Count -gt $(if ($named) { 1 } else { 0 }) -or $verbs.Count -gt 1) { continue }
        if (-not $thing -and -not ($names.Count -eq 1 -and $hinted)) { continue }
        # (a verb not known says nothing to filter by, and of one thing named it would ask something else)
        if ($verbs.Count -gt 0 -and ($names.Count -gt 0 -or $values.Count -gt 0)) { continue }
        if ($names.Count -eq 1) {
            # (without its noun, a name is one of a program only as it is written: "nginx", never "Rex", nor a thing told or known)
            if (-not $thing -and $names[0].Form -cmatch '^\p{Lu}\p{Ll}+$') { continue }
            if (Test-LambekToldWord -Word $names[0].Plain -Language $language) { continue }
            if ($names[0].Form -notmatch '^[A-Za-z0-9][A-Za-z0-9_.@-]*$') { continue }
            # (its state is what is asked: shown whatever it is)
            $values = [ordered]@{ Name = $names[0].Form }
        }
        elseif (@($things | Where-Object { $_ -in $plain } | Where-Object { Test-LambekToldWord -Word $_ -Language $language }).Count -gt 0) { continue }

        # The order that shows it, in the language of the question, with the values
        $verb = @($entry.Action.Verbs | Where-Object { $words.ContainsKey($_) -and @($words[$_]) -ccontains "s $type^l" -and $_ -notin @($lexicon.Interrogatives) }) | Select-Object -First 1
        $noun = @($things | Where-Object { $_ -in @($tokens | ForEach-Object { $_.Names }) }) + @($things | Sort-Object) | Select-Object -First 1
        if (-not $verb -or -not $noun) { continue }
        # (a noun alone may ask for more, "show process": as the user wrote it, or as the pack shows it, first)
        $plan = $null
        # (the noun may be a value itself: the "errors" of a log)
        $levels = @($entry.Action.Parameters | Where-Object { $_.ContainsKey('Words') } | ForEach-Object { $_.Name })
        foreach ($order in @(@($tokens | Where-Object { @($_.Names | Where-Object { $_ -in $things }).Count -gt 0 } | ForEach-Object { "$verb $($_.Plain)" }) + @("$verb $noun") + @($entry.Action.Examples[$language] | Where-Object { $_ }))) {
            $plan = New-LambekPlan -Text $order -NoRecall -Bare
            if ($plan.Status -eq 'Ready' -and @($plan.Steps).Count -eq 1 -and $plan.Steps[0].Action -eq $entry.Action.Id -and @($plan.Steps[0].Parameters.Keys | Where-Object { $_ -notin $levels }).Count -eq 0) { break }
            $plan = $null
        }
        if (-not $plan) { continue }
        foreach ($name in $values.Keys) { $plan = Set-LambekPlanParameter -Plan $plan -Step 1 -Name $name -Value "$($values[$name])" }
        if ($plan.Status -ne 'Ready') { continue }
        $plan.Original = $Text
        return $plan
    }
    return $null
}
