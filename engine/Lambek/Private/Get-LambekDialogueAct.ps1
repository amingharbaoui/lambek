function Get-LambekDialogueAct {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Request,

        [Parameter(Mandatory)]
        [pscustomobject] $Grammar
    )

    # What kind of message this is, before any action is chosen: an order to carry out (Order), something the user
    # tells (Report), a question about how things are (Question), or a sentence about something else (Other).
    # Only an order may become an action. The words that tell them apart are in the language file; without them, all is an order
    $lexicon = Get-LambekLexicon -Language $Request.Language
    $order = [pscustomobject]@{ Kind = 'Order'; Rule = $null; Say = $null; Subject = $null }
    $dialogue = $lexicon.Dialogue
    if (-not $dialogue) { return $order }

    $tokens = @($Request.Tokens)
    # (a sentence opened by a negation, or by a word and its negation, is an order said not to do: "Non chiedere
    # conferma...", "Vraag niet om...", "Do not prompt...")
    # (a word first that is someone, "Paul ne supprime pas...", "je ne veux pas...", is a subject, not an order)
    $negatedOpening = $tokens.Count -ge 2 -and $tokens[0] -in @($lexicon.Negations)
    if (-not $negatedOpening -and $tokens.Count -ge 2 -and $tokens[1] -in @($lexicon.Negations) -and
        $tokens[0] -notin @($dialogue['Speakers']) -and $tokens[0] -notin @($dialogue['Addressee']) -and $tokens[0] -notin @($dialogue['Others'])) {
        $firstModel = Get-LambekFormModel -Language $Request.Language
        $firstRead = if ($firstModel) { @($firstModel.ReadText("$($Request.Original)") | Where-Object { "$($_.Upos)" -ne 'PUNCT' }) | Select-Object -First 1 } else { $null }
        $negatedOpening = $firstRead -and "$($firstRead.Upos)" -notin 'PROPN', 'PRON', 'DET' -and (ConvertTo-LambekNormalizedText -Text "$($firstRead.Form)") -eq $tokens[0]
    }
    $words = @($Request.Words)
    if ($tokens.Count -eq 0 -or $tokens.Count -ne $words.Count) { return $order }

    $typed = @{}
    foreach ($item in @($Grammar.Assignment)) { $typed[[int] $item.Position] = "$($item.Type)" }
    # The verbs of the actions, where they stand: a question word read as a verb is not one of them
    $verbs = @($typed.Keys | Where-Object { $typed[$_] -match '(^|\s)s(\s|$)' -and $words[$_] -notin $lexicon.Interrogatives } | Sort-Object)
    $entities = @($Request.Entities | Where-Object { $_.Type -ne 'number' })
    # "y a-t-il...", "qu'est-ce que j'ai...": the subject after its verb asks; what would be read as told is then a question
    $inverted = Test-LambekInversion -Request $Request
    $act = {
        param($kind, $rule, $subject)
        if ($kind -eq 'Report' -and $inverted) { $kind = 'Question'; $rule = 'inversion' }
        [pscustomobject]@{ Kind = $kind; Rule = $rule; Say = $dialogue.Say[$kind]; Subject = $subject }
    }

    # "what have I told you": everything told in the conversation is asked for
    $plain = ((ConvertTo-LambekNormalizedText -Text "$($Request.Original)") -replace '[^\p{L}\p{N}]+', ' ').Trim()
    if ($plain -in @($dialogue['Everything'])) { return & $act 'Question' 'told' }
    # "forget what I told you": the only words that erase it
    if ($plain -in @($dialogue['Forget'])) { return & $act 'Question' 'forget' }
    # "what did I delete yesterday", "did I delete...": a question word first, then a subject and a verb, asks what was told
    $asked = $tokens[0] -in @($dialogue['Asked'])

    # "how do I delete...", "what is a .log file": the sentence opens as a question about how things are
    # (as read, or as written: "quand est-ce que le..." keeps its words there)
    $opening = $tokens -join ' '
    foreach ($phrase in @($dialogue['Questions'])) {
        if ($opening -eq $phrase -or $opening.StartsWith("$phrase ") -or $plain -eq $phrase -or $plain.StartsWith("$phrase ")) { return & $act 'Question' 'opening' }
    }

    foreach ($verb in $verbs) {
        # "yesterday I deleted...", "my boss moved...": the verb has a subject, and it is not Lambek.
        # Read back from the verb, as far as a noun or a place; "I want to...", "j'aimerais que tu..." stay orders
        $wish = $false
        for ($i = $verb - 1; $i -ge 0 -and $i -ge $verb - 5; $i--) {
            $token = $tokens[$i]
            if ($token -match '^_[a-z]+_$' -or ($typed.ContainsKey($i) -and $typed[$i] -notmatch '\^')) { break }
            if ($token -in @($dialogue['Addressee'])) { break }
            if ($token -in @($dialogue['Wishes'])) { $wish = $true; continue }
            if ($token -in @($dialogue['Speakers'])) {
                if ($asked) { return & $act 'Question' 'recall' ([pscustomobject]@{ Position = $i; Verb = $verb; Person = 'speaker'; Wish = $wish }) }
                if (-not $wish) { return & $act 'Report' 'subject' ([pscustomobject]@{ Position = $i; Verb = $verb; Person = 'speaker'; Wish = $false }) }
                break
            }
            if ($token -in @($dialogue['Others'])) {
                # "from my desktop delete...": after a word of place, it is not the subject
                if ($i -gt 0 -and $typed.ContainsKey($i - 1) -and $typed[$i - 1] -match 'd\^l') { break }
                if ($asked) { return & $act 'Question' 'recall' ([pscustomobject]@{ Position = $i; Verb = $verb; Person = 'other'; Wish = $wish }) }
                return & $act 'Report' 'subject' ([pscustomobject]@{ Position = $i; Verb = $verb; Person = 'other'; Wish = $wish })
            }
        }

        # "the delete key is broken", "la liste des courses": an article right before it makes the verb a noun
        # (not in a sentence opened by an order said with its negation: "Vraag niet om bevestiging voor het verwijderen
        # van bestanden", the act said as a noun is what the order is about, and the negation is still asked)
        if ($entities.Count -eq 0 -and $verb -gt 0 -and -not $negatedOpening) {
            $before = $tokens[$verb - 1]
            # (an article anywhere right before it too, after a word that is no verb of an action: "voici la liste")
            if ($before -in @($dialogue['Determiners']) -or ($verb -eq 1 -and $before -in @($dialogue['Articles'])) -or
                ($verb -ge 2 -and $before -in @($dialogue['Articles']) -and ($verb - 2) -notin $verbs)) { return & $act 'Other' 'noun' }
        }
    }

    # "Le chateau a ete detruit", "Tom made it on time", "la police recherche un tueur": the verb of the action is said
    # as the forms model of the language reads it in the sentence, in the past, as a participle or in the future, or
    # in the third person right after a noun or a name, its subject: something told, never an order. (A verb in the
    # present alone is not enough: "efface les vieux logs" reads as one too, and is an order)
    # (a question is never told: "combien de livres a ecrit Victor Hugo ?"; nor an order set in another frame, which
    # is said as such later: "Paul veut afficher...", "hier, Paul a voulu...")
    $model = Get-LambekFormModel -Language $Request.Language
    # (a question whose verb of the action is said in the past or as a participle asks what was done, and is no order:
    # "which files were deleted?", "welche Dateien wurden geloescht?"; read only when the model reads its words one for one)
    if ($model -and $verbs.Count -gt 0 -and "$($Request.Original)".Trim() -match '\?$') {
        $all = @($model.ReadText("$($Request.Original)") | Where-Object { "$($_.Upos)" -ne 'PUNCT' })
        # (a thing put in a place of its own, "_path_" for "C:\Temp", takes the words read up to the next token)
        $questionRead = [System.Collections.Generic.List[object]]::new()
        $oneForOne = $true
        $j = 0
        for ($i = 0; $oneForOne -and $i -lt $tokens.Count; $i++) {
            if ($j -ge $all.Count) { $oneForOne = $false; break }
            if ($tokens[$i] -match '^_[a-z]+_$') {
                $questionRead.Add($all[$j]); $j++
                $next = $(if ($i + 1 -lt $tokens.Count) { $tokens[$i + 1] } else { $null })
                while ($j -lt $all.Count -and ($null -eq $next -or (ConvertTo-LambekNormalizedText -Text "$($all[$j].Form)") -ne $next)) { $j++ }
                continue
            }
            if ((ConvertTo-LambekNormalizedText -Text "$($all[$j].Form)") -ne $tokens[$i]) { $oneForOne = $false; break }
            $questionRead.Add($all[$j]); $j++
        }
        if ($j -ne $all.Count) { $oneForOne = $false }
        $questionRead = @($questionRead)
        if ($oneForOne) {
            foreach ($verb in $verbs) {
                if ($questionRead[$verb].Doubt -or "|$($questionRead[$verb].Feats)|" -match '\|Typo=Yes\|') { continue }
                $wished = @($questionRead[0..([math]::Max(0, $verb - 1))] | Where-Object { $_ -ne $questionRead[$verb] -and "$($_.Upos)" -in 'VERB', 'AUX' -and "|$($_.Feats)|" -match '\|(VerbForm=Inf|Mood=Cnd|Mood=Sub)\|' }).Count -gt 0
                if ($wished) { continue }
                $feats = "|$($questionRead[$verb].Feats)|"
                if ($feats -match '\|Tense=Past\|' -or ($feats -match '\|VerbForm=Part\|' -and $feats -notmatch '\|VerbForm=Inf\|')) { return & $act 'Question' 'form' }
            }
        }
    }
    if ($model -and $verbs.Count -gt 0 -and "$($Request.Original)".Trim() -and "$($Request.Original)".Trim() -notmatch '\?$' -and
        -not (Get-LambekRequestFrame -Request $Request -Grammar $Grammar)) {
        $readings = @($model.ReadText("$($Request.Original)") | Where-Object { "$($_.Upos)" -ne 'PUNCT' -or "$($_.Form)" -eq ',' })
        # (the readings, words only, are those of the tokens, one for one, or nothing is said here; a word the model
        # reads as two, "no" as "em o", "al" as "a el", takes the first of them)
        $read = @($readings | Where-Object { "$($_.Upos)" -ne 'PUNCT' })
        $corrected = @($Request.Corrections | ForEach-Object { "$(ConvertTo-LambekNormalizedText -Text "$($_.From)")>$(ConvertTo-LambekNormalizedText -Text "$($_.To)")" })
        $wordsRead = [System.Collections.Generic.List[object]]::new()
        $same = $true
        $j = 0
        for ($i = 0; $same -and $i -lt $tokens.Count; $i++) {
            if ($j -ge $read.Count) { $same = $false; break }
            $form = ConvertTo-LambekNormalizedText -Text "$($read[$j].Form)"
            $next = $(if ($i + 1 -lt $tokens.Count) { $tokens[$i + 1] } else { $null })
            # (a word the reading corrected is the word written: "escribi" read as "escribe")
            if ($form -eq $tokens[$i] -or "$form>$($tokens[$i])" -in $corrected) { $wordsRead.Add($read[$j]); $j++; continue }
            # (a thing put in a place of its own, "_duration_" for "cinco anos", takes the words up to the next token)
            if ($tokens[$i] -match '^_[a-z]+_$') {
                $wordsRead.Add($read[$j]); $j++
                while ($j -lt $read.Count -and $null -ne $next -and $next -notmatch '^_[a-z]+_$' -and (ConvertTo-LambekNormalizedText -Text "$($read[$j].Form)") -ne $next) { $j++ }
                if ($null -eq $next) { $j = $read.Count }
                continue
            }
            $after = $(if ($j + 2 -lt $read.Count) { ConvertTo-LambekNormalizedText -Text "$($read[$j + 2].Form)" } else { $null })
            if ($j + 1 -lt $read.Count -and (($null -eq $next -and $j + 2 -eq $read.Count) -or ($null -ne $next -and ($after -eq $next -or $next -match '^_[a-z]+_$')))) {
                $wordsRead.Add($read[$j]); $j += 2; continue
            }
            $same = $false
        }
        if ($j -ne $read.Count) { $same = $false }
        $wordsRead = @($wordsRead)
        # (a word the model reads as a typo it guessed, Typo=Yes in its features, is only guessed too: "show the last
        # errors" read as "showed", in the past, is no story told)
        $unsure = { param($reading) $reading.Doubt -or "|$($reading.Feats)|" -match '\|Typo=Yes\|' }
        # (the infinitive that closes an order is neither past nor said of its thing: "den Dienst spooler starten")
        $closes = Test-LambekClosingOrder -Request $Request -Grammar $Grammar
        $closing = { param($at) $closes -and $at -eq $tokens.Count - 1 }
        if ($same) {
            # (a word the model only guesses never decides: "ecris" without its accent is no participle; and a verb
            # wished or due before it makes it the thing asked: "the files must be deleted", "I would like them deleted")
            foreach ($verb in $verbs) {
                if (& $unsure $wordsRead[$verb]) { continue }
                if (& $closing $verb) { continue }
                $wished = @($wordsRead[0..([math]::Max(0, $verb - 1))] | Where-Object { $_ -ne $wordsRead[$verb] -and "$($_.Upos)" -in 'VERB', 'AUX' -and "|$($_.Feats)|" -match '\|(VerbForm=Inf|Mood=Cnd|Mood=Sub)\|' }).Count -gt 0
                if ($wished) { continue }
                $feats = "|$($wordsRead[$verb].Feats)|"
                # (the word that opens the message, read as a participle when it is also written so for an order: "copie tous
                # les fichiers...")
                if ($verb -eq 0 -and $feats -match '\|VerbForm=Part\|' -and
                    @($model.Analyze($tokens[0]) | Where-Object { "$($_.Upos)" -eq 'VERB' -and "|$($_.Feats)|" -match '\|VerbForm=Fin\|' -and "|$($_.Feats)|" -notmatch '\|Tense=(Past|Imp|Fut)\|' }).Count -gt 0) { continue }
                # (nor one that opens it with "me" right after it: an order typed with the accent of a participle, "cree moi un
                # dossier")
                if ($verb -eq 0 -and $feats -match '\|VerbForm=Part\|' -and $wordsRead.Count -gt 1 -and "$($wordsRead[1].Upos)" -eq 'PRON' -and "|$($wordsRead[1].Feats)|" -match '\|Person=1\|') { continue }
                if ($feats -match '\|Tense=(Past|Fut)\|' -or ($feats -match '\|VerbForm=Part\|' -and $feats -notmatch '\|VerbForm=Inf\|')) { return & $act 'Report' 'form' }
            }
            # (and so is a sentence whose verbs before the one of the action say the past or the future, "Ich dachte
            # nicht, dass...", or whose first verb is said in the third person right after a noun, a name or the
            # adjective of one, its subject: "La Sorciere Noire enleve...", with no comma between: "Paul, efface..."
            # calls Paul)
            $first = $verbs[0]
            $finite = $null
            for ($i = 0; $i -lt $wordsRead.Count; $i++) {
                $feats = "|$($wordsRead[$i].Feats)|"
                if ("$($wordsRead[$i].Upos)" -notin 'VERB', 'AUX' -or $feats -notmatch '\|VerbForm=Fin\|' -or (& $unsure $wordsRead[$i])) { continue }
                if ($i -lt $first -and $feats -match '\|Tense=(Past|Fut)\|') { return & $act 'Report' 'form' }
                if ($null -eq $finite) { $finite = $i }
            }
            if ($null -ne $finite -and $finite -gt 0 -and $finite -le $first) {
                $feats = "|$($wordsRead[$finite].Feats)|"
                $at = [Array]::IndexOf($readings, $wordsRead[$finite])
                $before = $(if ($at -gt 0) { $readings[$at - 1] } else { $null })
                # (a thing of the packs right before it is what the order acts on, not its subject: "die geloeschten Dateien
                # wiederherstellen", the German infinitive read as a third person)
                if (-not (& $closing $finite) -and -not (& $unsure $wordsRead[$finite]) -and $feats -match '\|Person=3\|' -and $feats -match '\|Mood=Ind\|' -and $before -and "$($before.Upos)" -in 'NOUN', 'PROPN', 'ADJ' -and
                    $tokens[$finite - 1] -notin @($dialogue['Addressee']) -and -not ($typed.ContainsKey($finite - 1) -and $typed[$finite - 1] -notmatch '\^')) { return & $act 'Report' 'form' }
            }
            # (an order opens with its verb, after a name called or a word of wish at most. A message naming no file
            # whose verb of the action comes after a noun the packs do not know, "A los ninos les gusta ver la
            # television", "Perdon por lo que escribi", or after another verb said, the verb of the action said too,
            # "Hay momentos en los que te encuentro...", "Het is ... de bedoeling dat je in je schoolboek schrijft", is
            # told: "les photos de vacances, trie-les" calls them first, and "could you delete...", "je veux que tu
            # effaces..." wish it)
            # (a verb whose particle comes later is another verb: "Zoek het woord op in het woordenboek" looks a word up,
            # "opzoeken", and searches no files; the particle names no thing of its own after it, and the verb with it
            # is one the dictionary knows; a message naming files keeps its verb)
            $packNoun = @($typed.Keys | Where-Object { $_ -ne $first -and $_ -lt $wordsRead.Count -and "$($wordsRead[$_].Upos)" -in 'NOUN', 'PROPN' }).Count -gt 0
            if ($entities.Count -eq 0 -and -not $packNoun -and "$($wordsRead[$first].Lemma)") {
                $dictionary = Get-LambekDictionary -Language $Request.Language
                for ($i = $first + 1; $dictionary -and $i -lt $wordsRead.Count; $i++) {
                    if ("$($wordsRead[$i].Upos)" -notin 'ADP', 'ADV', 'PART') { continue }
                    $then = $(if ($i + 1 -lt $wordsRead.Count) { "$($wordsRead[$i + 1].Upos)" } else { '' })
                    if ($then -in 'DET', 'NOUN', 'PROPN', 'NUM', 'ADJ', 'PRON') { continue }
                    $joined = "$($wordsRead[$i].Form)".ToLowerInvariant() + "$($wordsRead[$first].Lemma)".ToLowerInvariant()
                    if (@($dictionary.Senses($joined, $Request.Language, 'v')).Count -gt 0) { return & $act 'Other' 'particle' }
                }
            }
            if ($entities.Count -eq 0 -and -not (& $unsure $wordsRead[$first])) {
                $calledOrWished = @($tokens[0..([math]::Max(0, $first - 1))] | Where-Object { $_ -in @($dialogue['Wishes']) }).Count -gt 0
                if ($first -gt 0 -and -not $calledOrWished -and -not $negatedOpening) {
                    $featsFirst = "|$($wordsRead[$first].Feats)|"
                    $saidToo = $featsFirst -match '\|VerbForm=Fin\|' -and $featsFirst -match '\|Mood=Ind\|'
                    # (or the verb of the action stands in a clause of another verb said: "Het spijt me dat ik je zo
                    # lang heb laten wachten")
                    $saidBefore = $false
                    for ($i = 0; $i -lt $first; $i++) {
                        $word = $wordsRead[$i]
                        if (& $unsure $word) { continue }
                        $at = [Array]::IndexOf($readings, $word)
                        $comma = $at + 1 -lt $readings.Count -and "$($readings[$at + 1].Form)" -eq ','
                        if ("$($word.Upos)" -in 'NOUN', 'PROPN' -and -not $typed.ContainsKey($i) -and -not $comma -and $tokens[$i] -notin @($dialogue['Addressee'])) { return & $act 'Report' 'subject' }
                        $feats = "|$($word.Feats)|"
                        $said = "$($word.Upos)" -in 'VERB', 'AUX' -and $feats -match '\|VerbForm=Fin\|' -and $feats -match '\|Mood=Ind\|'
                        if ($saidToo -and $said) { return & $act 'Report' 'form' }
                        if ($said) { $saidBefore = $true }
                        if ($saidBefore -and "$($word.Upos)" -eq 'SCONJ') { return & $act 'Report' 'form' }
                    }
                }
            }
        }
    }

    # "find me a good restaurant in Brussels": an order, but nothing in it is known to the packs:
    # no place, no file, no kind, no pronoun, and at least two words they have never seen
    if ($verbs.Count -gt 0 -and $entities.Count -eq 0) {
        $known = @($typed.Keys | Where-Object { $_ -notin $verbs -and $typed[$_] -notmatch '\^' })
        # (a pronoun that is also an article, "la", "los", "de", is one only last or right before the verb: "affiche
        # la documentation", "muestra los grupos" name a thing the packs do not know, "los muestra" or "toon ze" does not)
        $pronoun = @(for ($i = 0; $i -lt $tokens.Count; $i++) {
                if ($tokens[$i] -notin @($lexicon.FollowUp['Pronouns'])) { continue }
                if ($tokens[$i] -in @($dialogue['Articles']) -and $i + 1 -lt $tokens.Count -and ($i + 1) -notin $verbs) { continue }
                $tokens[$i]
            })
        # (a word with a hyphen, kept aside, is a word the packs have never seen too: "Toon de lokale DNS-cache")
        $strange = @(@(for ($i = 0; $i -lt $tokens.Count; $i++) {
                    if ($typed.ContainsKey($i) -or $tokens[$i] -match '^_[a-z]+_$') { continue }
                    if ($lexicon.StopWords.Contains($tokens[$i]) -or $lexicon.StopWords.Contains($words[$i])) { continue }
                    # (the name of Lambek, said to call him, is no thing: "Lambek, supprime les logs")
                    if ($tokens[$i] -eq 'lambek') { continue }
                    $tokens[$i]
                }) + @($(if ($Request.PSObject.Properties['Joined']) { @($Request.Joined) })) | Where-Object { $_ })
        if ($known.Count -eq 0 -and $pronoun.Count -eq 0 -and $strange.Count -ge 2) { return & $act 'Other' 'nothing known' }
    }
    return $order
}
