function ConvertTo-LambekOtherSideLearned {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $Text,

        [Parameter(Mandatory)]
        [string] $Language,

        # Turned back: what Lambek says of the user, said as the user says it ("eres un estudiante" is "soy un
        # estudiante"), to be read as he would read it; said as it is when nothing in it is of either side
        [switch] $Back
    )

    # The same sentence said from the other side, in a language whose dialogue Lambek learned ("yo soy un estudiante"
    # is "eres un estudiante" when Lambek says it back), by what its forms model reads, nothing written by hand. A word that points
    # at the speaker (a pronoun or a possessive tagged Person=1) becomes the word its treebanks tag the same way for the
    # one spoken to (Person=2), among the words the language learned for him (Addressee), the one tagged most like it
    # ("io" -> "tu", never "te"); in a language that leaves the subject out (Get-LambekSubjectDropped) the subject
    # goes ("eres"); the verb conjugated for the speaker is conjugated for the one spoken to (Inflect). Nothing is said
    # when one of them cannot be found, or when the verb does not say its person ("ik werk"); a sentence that already
    # speaks to Lambek is not turned; one with nothing of either side in it is said as it is
    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $null }
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    # (the person turned from, the one turned to, and the words the language learned for the one turned to)
    $from = $(if ($Back) { '2' } else { '1' })
    $to = $(if ($Back) { '1' } else { '2' })
    $theirs = @($data[$(if ($Back) { 'Speaker' } else { 'Addressee' })] | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
    if ($theirs.Count -eq 0) { return $null }
    $words = @([regex]::Matches($Text, '[\p{L}]+') | ForEach-Object { $_ })
    if ($words.Count -eq 0) { return $null }
    $tags = @($model.Read([string[]] @($words | ForEach-Object { $_.Value })))
    if ($tags.Count -ne $words.Count) { return $null }
    # (the tags each form was seen with, read from the treebanks: "tu" is a pronoun of the one spoken to)
    $seen = { param($form) $found = $null; if ($model.Tags.TryGetValue("$form".ToLowerInvariant(), [ref] $found)) { @($found) } else { @() } }
    if (@($words | Where-Object { @(& $seen $_.Value | Where-Object { $_ -match "\|Person=$to(\||$)" }).Count -gt 0 -and (ConvertTo-LambekNormalizedText -Text $_.Value) -in $theirs }).Count -gt 0) { return $null }
    $dropped = Get-LambekSubjectDropped -Language $Language
    $changes = [System.Collections.Generic.List[object]]::new()
    $waits = $false
    $number = ''
    # (the verbs as the language says them right after the one spoken to, learned from its own sentences where English
    # says "you": "je hebt", "voce tem" (General.Addressed); for the verbs its treebanks do not tag for the person, or
    # never saw for him; and where the subject turned is, to say the word they were learned after)
    $addressed = $null
    $learned = (Get-LambekLexicon -Language $Language).Dialogue['General']
    if (-not $Back -and $learned -and $learned['Addressed']) { $addressed = $learned['Addressed'] }
    $subjectAt = -1
    $subjectWord = ''
    $speakers = @($data['Speaker'] | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
    # (turned back, the one spoken to and his verb as they were learned together, "je bent", "voce e": the speaker and
    # his verb as they were learned together for the same verb and tense, "ik ben", "eu sou")
    $done = @{}
    if ($Back -and $learned -and $learned['Addressed'] -and $learned['Speaking']) {
        $byPair = @{}
        foreach ($key in @($learned['Addressed'].Keys)) { if ($learned['Speaking'].Contains($key)) { $byPair["$($learned['Addressed'][$key])"] = "$($learned['Speaking'][$key])" } }
        for ($i = 0; $i + 1 -lt $words.Count; $i++) {
            $pairSaid = "$($words[$i].Value.ToLowerInvariant()) $($words[$i + 1].Value.ToLowerInvariant())"
            if (-not $byPair.ContainsKey($pairSaid)) { continue }
            $mine = @($byPair[$pairSaid] -split ' ')
            if ($mine.Count -ne 2) { continue }
            $changes.Add(@($i, $mine[0])); $changes.Add(@(($i + 1), $mine[1]))
            $done[$i] = $true; $done[$i + 1] = $true
            $i++
        }
    }
    $byAddressed = {
        param([string] $verbLemma, [string] $verbFeats)
        if (-not $addressed) { return $null }
        $key = "$("$verbLemma".ToLowerInvariant())|$(if ($verbFeats -match '\|Tense=(\w+)\|') { $Matches[1] })"
        if (-not $addressed.Contains($key)) { return $null }
        $pair = @("$($addressed[$key])" -split ' ')
        if ($pair.Count -ne 2) { return $null }
        return , $pair
    }
    for ($i = 0; $i -lt $words.Count; $i++) {
        if ($done.ContainsKey($i)) { continue }
        $upos = "$($tags[$i].Upos)"
        $feats = "|$($tags[$i].Feats)|"
        # (a word its treebanks only ever tagged as saying whose, for the one turned from, read otherwise here by the
        # tagger: "Dein Baum", "Dein" read as a name at the head of the sentence; "Deine" read with no person)
        if ($feats -notmatch '\|Poss=Yes\|') {
            $own = @(& $seen $words[$i].Value)
            if ($own.Count -gt 0 -and @($own | Where-Object { "|$_|" -notmatch '\|Poss=Yes\|' }).Count -eq 0) {
                $whose = @($own | Where-Object { "|$_|" -match "\|Person=$from\|" -and ("$_" -like 'DET|*' -or "$_" -like 'PRON|*') } | Select-Object -First 1)
                if ($whose.Count -gt 0) {
                    $upos = $whose[0].Substring(0, $whose[0].IndexOf('|'))
                    $feats = "|$($whose[0].Substring($whose[0].IndexOf('|') + 1))|"
                }
            }
        }
        # (a word that says the speaker has it, learned where English says "my" (General.Mine), in a language whose
        # treebanks do not tag its person, "mio", "meu": the word learned where it says "your" (General.Yours), or the
        # form of its lemma the dictionary of the language gives, of the same gender and number: "minha" is "tua")
        if (-not $Back -and $upos -eq 'DET' -and $feats -notmatch '\|Person=') {
            $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
            if ($general -and (ConvertTo-LambekNormalizedText -Text $words[$i].Value) -in @($general['Mine'] | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })) {
                $made = Select-LambekOtherOwner -Model $model -Language $Language -Yours @($general['Yours'] | Where-Object { $_ }) -Feats $feats
                if (-not $made) { return $null }
                $changes.Add(@($i, $made))
                continue
            }
        }
        # (turned back, a form of the word learned where English says "your" that its treebanks never met, "Dein",
        # "Deine", or read as of someone else, "Deine" as "seine": the word learned where it says "my", of the same
        # gender and number, "Mein", "Meine")
        if ($Back -and $feats -notmatch "\|Person=$from\|" -and $upos -notin 'VERB', 'AUX', 'PUNCT') {
            $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
            $yours = @($general['Yours'] | Where-Object { $_ })
            if ($general -and $yours.Count -gt 0 -and @($general['Mine'] | Where-Object { $_ }).Count -gt 0) {
                $yourLemmas = @(foreach ($word in $yours) { $found = $null; if ($model.Tags.TryGetValue("$word", [ref] $found) -and @($found).Count -gt 0) { "$($model.LemmaFor("$word", @($found)[0]))".ToLowerInvariant() } })
                $form = $words[$i].Value.ToLowerInvariant()
                $itsLemmas = @($form) + @($(if ($model.Lexicon) { $entries = $null; if ($model.Lexicon.TryGet($form, [ref] $entries)) { @($entries | Where-Object { "$($_.Upos)" -in 'DET', 'PRON' } | ForEach-Object { "$($_.Lemma)".ToLowerInvariant() }) } }))
                if (@($itsLemmas | Where-Object { $_ -in $yourLemmas }).Count -gt 0) {
                    # (of the gender and number of the noun after it, when it was read without them: "dein" read as an adverb)
                    $as = $feats
                    if ($as -notmatch '\|Gender=' -and $i + 1 -lt $tags.Count) { $as = "|$($tags[$i + 1].Feats)|" }
                    $made = Select-LambekOtherOwner -Model $model -Language $Language -Yours @($general['Mine'] | Where-Object { $_ }) -Feats $as
                    # (none found: the word is left to what follows, which may know it otherwise)
                    if ($made) {
                        $changes.Add(@($i, $made))
                        continue
                    }
                }
            }
        }
        if ($upos -in 'PRON', 'DET' -and $feats -match "\|Person=$from\|") {
            $subject = $upos -eq 'PRON' -and ($feats -match '\|Case=([\w,]*\b)?Nom\b' -or $feats -notmatch '\|Case=') -and $feats -notmatch '\|(Poss=Yes|Clitic=Yes|Reflex=Yes)\|'
            if ($subject) {
                $waits = $true
                # (the number the subject says, which its verb agrees with: "io", one)
                $number = $(if ($feats -match '\|Number=(\w+)\|') { $Matches[1] } else { '' })
            }
            if ($subject) { $subjectAt = $changes.Count; $subjectWord = ConvertTo-LambekNormalizedText -Text $words[$i].Value }
            if ($subject -and $dropped) { $changes.Add(@($i, '')); continue }
            # (the same tags but for the other one, among the words learned for him, tagged most like this one)
            $wanted = "$upos$($feats.TrimEnd('|') -replace "Person=$from", "Person=$to")"
            $mine = @(& $seen $words[$i].Value | ForEach-Object { $_ -replace "Person=$from", "Person=$to" })
            $best = $null
            $score = -1.0
            # (a word that says whose is turned into one that says whose: among the words learned for it too, Dutch "jouw")
            $candidates = @($theirs)
            if ($feats -match '\|Poss=Yes\|') {
                $owners = @((Get-LambekLexicon -Language $Language).Dialogue['General']['Owners'] | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
                $candidates = @(@($theirs) + $owners | Select-Object -Unique)
            }
            foreach ($candidate in $candidates) {
                $tagged = @(& $seen $candidate)
                if (@($tagged | Where-Object { $_ -ceq $wanted }).Count -eq 0) { continue }
                $both = @($tagged | Where-Object { $_ -in $mine }).Count
                $either = @(@($tagged) + @($mine) | Select-Object -Unique).Count
                $like = $(if ($either -gt 0) { $both / $either } else { 0 })
                if ($like -gt $score -or ($like -eq $score -and [string]::CompareOrdinal($candidate, $best) -lt 0)) { $best = $candidate; $score = $like }
            }
            # (none its treebanks saw so, as they seldom speak to anyone: the form so of the lemma of one of those words
            # that is of the same kind for him, as the lemmas like it make it, "dein" of "deinen", as "mein" of "meinen")
            if (-not $best) {
                $want = $wanted.Substring($upos.Length + 1)
                foreach ($candidate in $candidates) {
                    foreach ($tag in @(& $seen $candidate)) {
                        if ($tag -notlike "$upos|*" -or "|$tag|" -notmatch "\|Person=$to\|" -or (("|$tag|" -match '\|Poss=Yes\|') -ne ($feats -match '\|Poss=Yes\|'))) { continue }
                        $how = ''
                        $made = @($model.Inflect($model.LemmaFor($candidate, $tag), $upos, $want, [ref] $how) | Where-Object { $_ })
                        if ($made.Count -gt 0 -and $how -in 'seen', 'like', 'bridged') { $best = "$($made[0])"; break }
                    }
                    if ($best) { break }
                }
            }
            # (nor one made so: the ending this word has after its own lemma, put after the lemma of the other's, "meine"
            # is "mein" and "e", so "deine")
            if (-not $best -and $feats -match '\|Poss=Yes\|') {
                $own = "$($tags[$i].Lemma)".ToLowerInvariant()
                $form = $words[$i].Value.ToLowerInvariant()
                if ($own -and $form.StartsWith($own)) {
                    foreach ($candidate in $candidates) {
                        $tag = @(& $seen $candidate | Where-Object { "$_" -like "$upos|*" -and "|$_|" -match "\|Person=$to\|" -and "|$_|" -match '\|Poss=Yes\|' } | Select-Object -First 1)
                        if ($tag.Count -eq 0) { continue }
                        $theirLemma = "$($model.LemmaFor($candidate, $tag[0]))".ToLowerInvariant()
                        if ($theirLemma -and $theirLemma -ne $own) { $best = $theirLemma + $form.Substring($own.Length); break }
                    }
                }
            }
            if (-not $best) { return $null }
            # (written as the treebanks write it, with its accent: "tu" learned is "tu" written)
            $written = @($model.Tags.Keys | Where-Object { (ConvertTo-LambekNormalizedText -Text $_) -eq $best -and @(& $seen $_ | Where-Object { $_ -ceq $wanted }).Count -gt 0 } | Select-Object -First 1)
            $changes.Add(@($i, $(if ($written.Count -gt 0) { $written[0] } else { $best })))
            continue
        }
        $lemma = "$($tags[$i].Lemma)"
        # (right after the one turned said as the subject, or first in a sentence where no verb was read, the verb its
        # dictionary, then its treebanks, then how its forms end conjugate for him, when the tagger read the word
        # otherwise or as the treebanks never saw it: "io lavoro", "lavoro" read as the noun; "ich arbeite", read as a
        # past; "Trabajas", read as a noun)
        $verbless = $i -eq 0 -and @($tags | Where-Object { "$($_.Upos)" -in 'VERB', 'AUX' }).Count -eq 0
        $attestedHere = $upos -in 'VERB', 'AUX' -and @(& $seen $words[$i].Value | Where-Object { $_ -ceq "$upos|$($tags[$i].Feats)" }).Count -gt 0
        # (and a verb read for him with tags its treebanks never saw on it: "Sono" read as the plural)
        $unseen = $upos -in 'VERB', 'AUX' -and $feats -match "\|Person=$from\|" -and -not $attestedHere
        if (($waits -or $verbless -or $unseen) -and -not $attestedHere) {
            $form = $words[$i].Value.ToLowerInvariant()
            $readings = [System.Collections.Generic.List[object]]::new()
            $entries = $null
            if ($model.Lexicon -and $model.Lexicon.TryGet($form, [ref] $entries)) { foreach ($entry in @($entries)) { $readings.Add(@("$($entry.Upos)", "$($entry.Lemma)", "$($entry.Feats)")) } }
            # (then as its treebanks tagged it, with the lemma read for that tag)
            foreach ($tag in @(& $seen $form)) { $readings.Add(@($tag.Substring(0, $tag.IndexOf('|')), $model.LemmaFor($form, $tag), $tag.Substring($tag.IndexOf('|') + 1))) }
            # (how its letters end, only for the first word of a sentence where no verb was read: "Trabajas")
            if ($verbless) { foreach ($entry in @($model.Analyze($form))) { $readings.Add(@("$($entry.Upos)", "$($entry.Lemma)", "$($entry.Feats)")) } }
            $conjugated = @($readings | Where-Object {
                    $own = "|$($_[2])|"
                    $_[0] -in 'VERB', 'AUX' -and $own -match "\|Person=$from\|" -and $own -notmatch '\|VerbForm=(Inf|Part|Ger)\|' -and
                    (-not $number -or $own -notmatch '\|Number=' -or $own -match "\|Number=$number\|")
                } | Select-Object -First 1)
            if ($conjugated.Count -gt 0) {
                $upos = $(if ($upos -eq 'AUX') { 'AUX' } else { "$($conjugated[0][0])" })
                $feats = "|$($conjugated[0][2])|"
                $lemma = "$($conjugated[0][1])"
            }
            # (a word read as a verb of his that nothing gives as one is not one: "Nemo", a name read as a verb)
            elseif ($unseen -and -not $waits) { continue }
        }
        if ($upos -in 'VERB', 'AUX' -and ($waits -or $feats -match "\|Person=$from\|")) {
            # (the verb of the one turned as the subject agrees with him: "yo es" made from a sentence said of anyone
            # is "eres"; one that does not say its person is not turned)
            # (only for a verb said by the speaker: one that says so itself, or after a word learned for him, "ik"; never
            # after a name read as him, "Mimi")
            $learnedPair = $null
            if ($feats -match "\|Person=$from\|" -or ($subjectAt -ge 0 -and $subjectWord -in $speakers)) { $learnedPair = & $byAddressed $lemma $feats }
            $sayLearned = {
                # (the subject said as the verb was learned after it, in place of the one turned, or put before the verb
                # where the user left it out: "voce tem", never "tem" alone)
                if ($subjectAt -ge 0) { $changes[$subjectAt] = @($changes[$subjectAt][0], $learnedPair[0]); $changes.Add(@($i, $learnedPair[1])) }
                else { $changes.Add(@($i, "$($learnedPair[0]) $($learnedPair[1])")) }
            }
            if ($feats -notmatch '\|Person=\d\|') {
                if ($waits -and $learnedPair) { & $sayLearned; $waits = $false; $subjectAt = -1; continue }
                if ($waits) { return $null } else { continue }
            }
            # (said of the one turned, the reading of it its treebanks saw for him, when there is one: "io sono", read
            # as "they are", is "I am")
            if ($waits -and $feats -notmatch "\|Person=$from\|") {
                $agreeing = @(& $seen $words[$i].Value | Where-Object {
                        ($_ -like 'VERB|*' -or $_ -like 'AUX|*') -and "|$_|" -match "\|Person=$from\|" -and (-not $number -or "|$_|" -match "\|Number=$number\|")
                    } | Select-Object -First 1)
                if ($agreeing.Count -gt 0) { $feats = "|$($agreeing[0].Substring($agreeing[0].IndexOf('|') + 1))|" }
            }
            $target = $feats.Trim('|') -replace 'Person=\d', "Person=$to"
            # (in the number of its subject: "yo es", made from a sentence said of anyone, is said of one)
            if ($waits -and $number) { $target = $target -replace 'Number=\w+', "Number=$number" }
            # (only forms its treebanks saw with this very lemma so: "eres", "sei", "bist"; a form made from the lemmas
            # that end like it may be wrong where the treebanks seldom speak to anyone, "legghi" for "leggi", "sos" for
            # "es", and is not said)
            $how = ''
            $forms = @($model.Inflect($lemma, $upos, $target, [ref] $how) | Where-Object { $_ })
            if ($forms.Count -eq 0 -or $how -ne 'seen') {
                if ($learnedPair) { & $sayLearned; $waits = $false; $subjectAt = -1; continue }
                return $null
            }
            # (among them, the one its treebanks saw tagged so, when there is one: "eres", not "eras")
            $attested = @($forms | Where-Object { @(& $seen $_ | Where-Object { $_ -ceq "$upos|$target" }).Count -gt 0 })
            $said = "$(@($(if ($attested.Count -gt 0) { $attested } else { $forms }))[0])"
            # (turned back, a verb of the one spoken to said without its subject is said with the user's own, as he
            # would say it to be read alone: "eres un estudiante" is "yo soy un estudiante")
            if ($Back -and -not $waits -and $dropped -and $feats -match "\|Person=$from\|") {
                $subject = Get-LambekSubjectWord -Language $Language
                if (-not $subject) { return $null }
                $said = "$subject $said"
            }
            $changes.Add(@($i, $said))
            $waits = $false
        }
    }
    # (a subject turned round whose verb was not: "io lavoro" with "lavoro" read as a noun says nothing)
    if ($waits) { return $null }
    # (nothing of either side in it: said as it is)
    if ($changes.Count -eq 0 -and $Back) { return $Text }
    $result = [System.Text.StringBuilder]::new()
    $at = 0
    foreach ($change in @($changes | Sort-Object { [int] $_[0] })) {
        $match = $words[$change[0]]
        $with = "$($change[1])"
        if ($match.Value -cmatch '^\p{Lu}' -and $with) { $with = $with.Substring(0, 1).ToUpperInvariant() + $with.Substring(1) }
        [void] $result.Append($Text.Substring($at, $match.Index - $at)).Append($with)
        $at = $match.Index + $match.Length
    }
    [void] $result.Append($Text.Substring($at))
    $said = ($result.ToString() -replace ' {2,}', ' ').Trim()
    if (-not $said) { return $null }
    $said = $said.Substring(0, 1).ToUpper([cultureinfo]::InvariantCulture) + $said.Substring(1)
    if ($said -notmatch '[.!?]$') { $said += '.' }
    return $said
}
