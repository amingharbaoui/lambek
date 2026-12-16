function Get-LambekCountQuestion {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Request
    )

    # "combien de chats avons-nous en tout", "how many more cats do I have than my sister": the thing counted, then the
    # rest of the question read by the grammar as "what do we have", "qu'est-ce que j'ai". Who is asked about comes
    # from that reading; "en tout", "de plus que" and their like say how the numbers are put together
    $general = (Get-LambekLexicon -Language $Request.Language).Dialogue['General']
    if (-not $general -or -not $general['HowMany']) { return $null }
    # The words as they were typed: a word corrected towards a word of a pack ("frere" read as "creer") is not the word said
    $Request = Read-LambekRequest -Text (Repair-LambekPhrase -Text "$($Request.Original)") -Original "$($Request.Original)" -Language $Request.Language
    $tokens = [string[]] @($Request.Tokens)
    $how = Find-LambekPhrase -Tokens $tokens -Phrases @($general['HowMany'])
    if (-not $how) { return $null }
    $removed = [System.Collections.Generic.HashSet[int]]::new()
    for ($i = $how.At; $i -lt $how.At + $how.Length; $i++) { [void] $removed.Add($i) }
    $direction = $null
    $at = $how.At + $how.Length
    # ("how many more cats")
    if ($at -lt $tokens.Count -and $tokens[$at] -in @($general['More'])) { $direction = 'more'; [void] $removed.Add($at); $at++ }
    elseif ($at -lt $tokens.Count -and $tokens[$at] -in @($general['Fewer'])) { $direction = 'fewer'; [void] $removed.Add($at); $at++ }
    # The thing counted: after "de" in French ("combien ... de chats"), at once in English ("how many cats")
    $noun = -1
    if (@($general['CountOf']).Count -gt 0) {
        for ($j = $at; $j -lt $tokens.Count - 1; $j++) {
            if ($tokens[$j] -in @($general['CountOf'])) { $noun = $j + 1; [void] $removed.Add($j); break }
        }
    }
    else { $noun = $at }
    if ($noun -lt 0 -or $noun -ge $tokens.Count -or $tokens[$noun] -notmatch '^\p{L}+$') { return $null }
    [void] $removed.Add($noun)

    # "de plus que ma soeur", "than my sister": who the number is compared with, to the end of the question
    $compare = $null
    $kinds = @(
        @{ Direction = 'more'; Phrases = @($general['More']) + @() }
        @{ Direction = 'fewer'; Phrases = @($general['Fewer']) }
        @{ Direction = $direction; Phrases = @($general['Than']) }
    )
    foreach ($kind in $kinds) {
        if (-not $kind.Direction -or @($kind.Phrases).Count -eq 0) { continue }
        $found = Find-LambekPhrase -Tokens $tokens -Phrases $kind.Phrases -From ($noun + 1)
        if (-not $found -or $removed.Contains($found.At)) { continue }
        $direction = $kind.Direction
        $end = $tokens.Count
        $total = Find-LambekPhrase -Tokens $tokens -Phrases @($general['Total']) -From ($found.At + $found.Length)
        if ($total) { $end = $total.At }
        $who = @(for ($k = $found.At + $found.Length; $k -lt $end; $k++) { $tokens[$k] })
        if ($who.Count -eq 0) { return $null }
        for ($k = $found.At; $k -lt $end; $k++) { [void] $removed.Add($k) }
        $compare = Get-LambekWritten -Request $Request -Words $who
        break
    }
    $sum = $false
    $total = Find-LambekPhrase -Tokens $tokens -Phrases @($general['Total'])
    if ($total) { $sum = $true; for ($k = $total.At; $k -lt $total.At + $total.Length; $k++) { [void] $removed.Add($k) } }
    if ($direction -and -not $compare) { return $null }

    # The rest is a question of what: "qu'est-ce que j'ai", "que avons-nous", "what do we have"
    $rest = @(for ($k = 0; $k -lt $tokens.Count; $k++) { if (-not $removed.Contains($k)) { $tokens[$k] } })
    if ($rest.Count -eq 0) { return $null }
    $written = Get-LambekWritten -Request $Request -Words $rest
    # (each word that asks what, before the rest, and "est-ce que" after it where the language has it)
    $tries = @(@($general['WhatObject']) + @($general['What']) | Where-Object { $_ -and $_.Length -gt 2 } | ForEach-Object { "$_ $written" })
    if ($Request.Language -eq 'fr') {
        $tries = @("qu'est-ce que $written", "que $written")
        # "combien de chiens a ma voisine": the verb before its subject, read as "qu'est-ce que ma voisine a"
        $dictionary = Get-LambekDictionary -Language $Request.Language
        if ($rest.Count -gt 1 -and $dictionary -and @($dictionary.Lemmas($rest[0], $Request.Language) | Where-Object { $_.Pos -eq 'v' }).Count -gt 0) {
            $tries += "qu'est-ce que $(Get-LambekWritten -Request $Request -Words @($rest | Select-Object -Skip 1)) $(Get-LambekWritten -Request $Request -Words @($rest[0]))"
        }
    }
    $reading = $null
    foreach ($try in $tries) {
        try { $asked = ConvertTo-LambekRequest -Text $try -Language $Request.Language } catch { continue }
        $reading = Get-LambekGeneralReading -Request $asked
        if ($reading -and $reading.Kind -eq 'question' -and $reading.Asked -eq 'object' -and $reading.Roles.Count -eq 0) { break }
        $reading = $null
    }
    # "wie viele Katzen habe ich", "cuantos gatos tiene mi hermana": in a language with no word learned to ask what
    # (Dialogue.General.What), the verb that opens the rest before its subject, read as the sentence it asks about
    # with the thing counted ("ich habe Katzen", "mi hermana tiene gatos", "tengo gatos")
    if (-not $reading -and @(@($general['What']) + @($general['WhatObject']) | Where-Object { $_ }).Count -eq 0 -and $rest.Count -ge 1) {
        $counted = Get-LambekWritten -Request $Request -Words @($tokens[$noun])
        $subject = @($rest | Select-Object -Skip 1)
        # (and, when that does not read, the subject without what its treebanks read after it as an adverb or from a
        # preposition on: "wir insgesamt" is "wir", "en total" nothing)
        $subjects = [System.Collections.Generic.List[object]]::new()
        $subjects.Add($subject)
        $model = Get-LambekFormModel -Language $Request.Language
        if ($model -and $subject.Count -gt 0) {
            $tagged = @($model.Read([string[]] @($rest)))
            if ($tagged.Count -eq $rest.Count) {
                $cut = 1
                while ($cut -lt $tagged.Count -and "$($tagged[$cut].Upos)" -notin 'ADV', 'ADP') { $cut++ }
                if ($cut -lt $tagged.Count) { $subjects.Add(@($rest | Select-Object -Skip 1 -First ($cut - 1))) }
            }
        }
        foreach ($one in $subjects) {
            $said = "$(if (@($one).Count -gt 0) { "$(Get-LambekWritten -Request $Request -Words @($one)) " })$(Get-LambekWritten -Request $Request -Words @($rest[0])) $counted"
            try { $asked = ConvertTo-LambekRequest -Text $said -Language $Request.Language } catch { $asked = $null }
            if ($asked) {
                $reading = Get-LambekGeneralReading -Request $asked
                if (-not ($reading -and $reading.Kind -eq 'statement' -and $reading.Agent -in 'speaker', 'other' -and -not ($reading.PSObject.Properties['Negated'] -and $reading.Negated))) { $reading = $null }
            }
            if ($reading) { break }
        }
    }
    # (a verb said of us, "tenemos", "abbiamo": read as said of me, "tengo", and asked of everyone told about, added up;
    # the forms model of the language tags it so, Person=1 and Number=Plur, and makes its form for one)
    $ours = $false
    if (-not $reading -and @(@($general['What']) + @($general['WhatObject']) | Where-Object { $_ }).Count -eq 0 -and $rest.Count -ge 1) {
        $model = Get-LambekFormModel -Language $Request.Language
        $verb = @(if ($model) { $model.Read([string[]] @($rest[0])) })
        if ($verb.Count -eq 1 -and "$($verb[0].Upos)" -in 'VERB', 'AUX' -and "|$($verb[0].Feats)|" -match '\|Person=1\|' -and "|$($verb[0].Feats)|" -match '\|Number=Plur\|') {
            $how = ''
            $mine = @($model.Inflect("$($verb[0].Lemma)", "$($verb[0].Upos)", ("$($verb[0].Feats)" -replace 'Number=Plur', 'Number=Sing'), [ref] $how) | Where-Object { $_ })
            if ($mine.Count -gt 0 -and $how -eq 'seen') {
                try { $asked = ConvertTo-LambekRequest -Text "$($mine[0]) $(Get-LambekWritten -Request $Request -Words @($tokens[$noun]))" -Language $Request.Language } catch { $asked = $null }
                if ($asked) {
                    $reading = Get-LambekGeneralReading -Request $asked
                    if ($reading -and $reading.Kind -eq 'statement' -and $reading.Agent -eq 'speaker' -and -not ($reading.PSObject.Properties['Negated'] -and $reading.Negated)) { $ours = $true }
                    else { $reading = $null }
                }
            }
        }
    }
    if (-not $reading) { return $null }
    # (us said by a pronoun its treebanks tag so, "wir", "noi": everyone told about too)
    if (-not $ours -and @(@($general['What']) + @($general['WhatObject']) | Where-Object { $_ }).Count -eq 0) {
        $model = Get-LambekFormModel -Language $Request.Language
        if ($model) { $ours = @(@($model.Read([string[]] @($rest))) | Where-Object { "$($_.Upos)" -eq 'PRON' -and "|$($_.Feats)|" -match '\|Person=1\|' -and "|$($_.Feats)|" -match '\|Number=Plur\|' -and "|$($_.Feats)|" -notmatch '\|Poss=Yes\|' }).Count -gt 0 }
        # (or one of the words learned for the one who speaks that is none of those learned for him alone, as treebanks
        # that do not tag the number of "we" have it)
        if (-not $ours) {
            $alone = @((Get-LambekCategoryVocabulary -Language $Request.Language).Data['Speaker'] | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
            $ours = $alone.Count -gt 0 -and @($rest | Where-Object { (ConvertTo-LambekNormalizedText -Text "$_") -in @($general['Speakers']) -and (ConvertTo-LambekNormalizedText -Text "$_") -notin $alone }).Count -gt 0
        }
    }
    # "nous", "we": everyone told about, added up
    $holder = $reading.Agent
    if ($holder -eq 'speaker' -and ($ours -or @($rest | Where-Object { $_ -in @($general['Together']) }).Count -gt 0)) { $holder = 'all'; $sum = $true }
    [pscustomobject]@{
        Kind      = 'count'
        All       = $false
        Actions   = @("verb:$($reading.Verb)")
        Verb      = $reading.Verb
        Noun      = Get-LambekWritten -Request $Request -Words @($tokens[$noun])
        Holder    = $holder
        Name      = $reading.Name
        Total     = $sum
        Direction = $direction
        Compare   = $compare
    }
}
