function Expand-LambekCategoryDropped {
    param([object] $Sentence, [string[]] $Words, [object] $Group, [object[]] $Before, [string] $Language)

    # What a sentence that does not read is about when it names nobody. First, a question whose first word has a
    # capital only because it opens it ("Ladra Rex?", "Bellen Rex?", read as one named "Ladra Rex"): the same written
    # small. Then, in a language that leaves the subject out (Get-LambekSubjectDropped), a sentence opened by a verb
    # conjugated for neither the speaker nor the listener, as the forms model reads it: in the singular, of the one
    # told of last that agrees ("Rex es un perro. ladra?"); in the plural, of each of the group told together last
    # ("Rex y Max son perros. ladran?"), asked of each as with "ils". What is told so is kept only after one told of in
    # the same message ("Rex es un perro. Ladra."), never alone: "Borra el archivo." is said to the listener
    if ($Words.Count -eq 0) { return @() }
    # (the group told together last, if any, which a verb in the plural may be said of)
    $told = $Group
    $read = Read-LambekCategorySentence -Sentence $Sentence.Text -Language $Language -Question:$Sentence.Question
    if ($read) { return @() }
    $small = { param($word) $word.Substring(0, 1).ToLowerInvariant() + $word.Substring(1) }
    $first = $Words[0]
    if ($Sentence.Question -and $first -cmatch '^\p{Lu}') {
        $text = (@(& $small $first) + @($Words | Select-Object -Skip 1)) -join ' '
        if (Read-LambekCategorySentence -Sentence $text -Language $Language -Question) {
            return , [pscustomobject]@{ Original = $Sentence.Original; Text = $text; Question = $true; Correcting = $Sentence.Correcting }
        }
    }
    if (-not (Get-LambekSubjectDropped -Language $Language)) { return @() }
    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return @() }
    $plain = @($Words | ForEach-Object { $_ -replace '^\p{P}+', '' -replace '\p{P}+$', '' } | Where-Object { $_ })
    if ($plain.Count -eq 0) { return @() }
    $tags = @($model.Read([string[]] $plain))
    if ($tags.Count -ne $plain.Count) { return @() }
    # (the verb as the tagger reads it here, then as its dictionary and its treebanks give it: "sono" is "I am" as well
    # as "they are", read "they are" here; "ladra", "trabajo" read as nouns at the start. In a question, as the
    # dictionary gives it even when the treebanks saw it only as a noun, "trabajo", "lavoro"; told, only a word the
    # treebanks saw as a verb. Each reading is tried in that order, the first that says a sentence about the one
    # it then is about wins)
    $verb = $tags[0]
    $readings = [System.Collections.Generic.List[string]]::new()
    if ("$($verb.Upos)" -in 'VERB', 'AUX') { $readings.Add("|$($verb.Feats)|") }
    $form = $plain[0].ToLowerInvariant()
    $seen = $null
    $entries = $null
    $known = $model.Tags.TryGetValue($form, [ref] $seen) -and @($seen).Count -gt 0
    # (told, the dictionary is asked only for a word the treebanks never saw: one they saw as a verb is read as they
    # saw it, "crea" as "he creates", never as "creer" in the subjunctive, "yo crea", which the dictionary cannot tell)
    if ($model.Lexicon -and (-not $known -or $Sentence.Question) -and $model.Lexicon.TryGet($form, [ref] $entries)) {
        foreach ($entry in @($entries | Where-Object { "$($_.Upos)" -in 'VERB', 'AUX' })) { $readings.Add("|$($entry.Feats)|") }
    }
    if ($known) { foreach ($tag in @($seen | Where-Object { $_ -like 'VERB|*' -or $_ -like 'AUX|*' })) { $readings.Add("|$($tag.Substring($tag.IndexOf('|') + 1))|") } }
    if ($readings.Count -eq 0) { return @() }
    # (conjugated for the speaker in the singular, "soy", "trabajo": of the user, as "yo" says it; never for the
    # listener)
    $choices = @(foreach ($feats in $readings) {
            if ($feats -notmatch '\|(VerbForm=Fin|Mood=(Ind|Sub|Cnd)|Person=[123])\|' -or $feats -match '\|VerbForm=(Inf|Part|Ger)\|' -or $feats -match '\|Person=2\|' -or $feats -match '\|Mood=Imp\|' -or $feats -notmatch '\|Number=(Sing|Plur)\|') { continue }
            if ($feats -match '\|Person=1\|') { if ($feats -match '\|Number=Sing\|') { 'speaker' } }
            elseif ($feats -match '\|Number=(Sing|Plur)\|') { $Matches[1] }
        })
    $choices = @($choices | Select-Object -Unique)
    # (what a copula says agrees with the one it is said of: "uno studente" of one, "studenti" of several)
    $copula = "$($tags[0].Upos)" -eq 'AUX' -or @($readings | Where-Object { $_ -match '\|VerbType=Cop\|' }).Count -gt 0
    $gender = ''
    if ($copula) {
        for ($r = 1; $r -lt $tags.Count; $r++) {
            if ("$($tags[$r].Upos)" -in 'ADJ', 'NOUN', 'DET' -and "|$($tags[$r].Feats)|" -match '\|Number=(Sing|Plur)\|') {
                $said = $Matches[1]
                $choices = @($choices | Where-Object { if ($said -eq 'Sing') { $_ -ne 'Plur' } else { $_ -eq 'Plur' } })
                break
            }
        }
        # (the gender of what a copula says of the one, "es negra", "es una gata": the one it agrees with, "Luna")
        for ($r = 1; $r -lt $tags.Count; $r++) {
            if ("$($tags[$r].Upos)" -in 'ADJ', 'NOUN' -and "|$($tags[$r].Feats)|" -match '\|Gender=(Masc|Fem)\|') { $gender = $Matches[1]; break }
        }
    }
    if ($choices.Count -eq 0) { return @() }
    $rest = (@(& $small $plain[0]) + @($plain | Select-Object -Skip 1)) -join ' '
    # (told before, in this message: read again, each with the sentence it was told in)
    $here = @(foreach ($one in @($Before | Where-Object { -not $_.Question })) {
            $item = Read-LambekCategorySentence -Sentence $one.Text -Language $Language
            if ($item) { [pscustomobject]@{ Item = $item; Fact = $one } }
        })
    $about = { param($text, $key)
        $one = Read-LambekCategorySentence -Sentence $text -Language $Language -Question:$Sentence.Question
        $one -and $one.PSObject.Properties['Individual'] -and $one.Individual -and "$($one.Individual.Key)" -eq $key
    }
    $made = { param($text)
        $original = if ($Sentence.Question) { "$text ?" } else { "$($text.Substring(0, 1).ToUpperInvariant())$($text.Substring(1))" }
        [pscustomobject]@{ Original = $original; Text = $text; Question = $Sentence.Question; Correcting = $Sentence.Correcting }
    }
    $attempt = { param($number)
        if ($number -eq 'speaker') {
            $me = Get-LambekSubjectWord -Language $Language
            if (-not $me) { return @() }
            $text = "$me $rest"
            if (-not (& $about $text 'speaker')) { return @() }
            return , (& $made $text)
        }
        if ($number -eq 'Plur') {
            if (-not $told) { return @() }
            $names = @($told.Members | ForEach-Object { "$($_.Written)" })
            $together = (@($names | Select-Object -SkipLast 1) -join ', ') + " $($told.Join) $($names[-1])"
            if (-not $Sentence.Question) {
                if ($here.Count -eq 0) { return @() }
                $split = @(Split-LambekCategorySentence -Text "$together $rest." -Language $Language)
                $parts = @(Split-LambekCategoryCoordination -Sentences $split -Language $Language)
                if ($parts.Count -ge 2 -and @($parts | Where-Object { $_.PSObject.Properties['Group'] }).Count -eq $parts.Count) { return $parts }
                return @()
            }
            $each = [System.Collections.Generic.List[object]]::new()
            foreach ($member in $told.Members) {
                $text = "$($member.Written) $rest"
                if (-not (& $about $text "$($member.Key)")) { return @() }
                $each.Add([pscustomobject]@{ Original = "$text ?"; Text = $text; Question = $true; Correcting = $false; Each = $true; Member = "$($member.Written)"; Together = $together })
            }
            return @($each)
        }
        $script:CategoryResolving = $true
        try { $known = @(Get-LambekCategoryKnown -Language $Language) }
        finally { $script:CategoryResolving = $false }
        if (-not $Sentence.Question) {
            if ($here.Count -eq 0) { return @() }
            $known = @()
        }
        $who = Find-LambekCategoryReferent -Known (@($known) + @($here)) -Gender $gender -Number $number -Language $Language
        if (-not $who) { return @() }
        $text = "$($who.Written) $rest"
        if (-not (& $about $text "$($who.Key)")) { return @() }
        return , (& $made $text)
    }
    foreach ($number in $choices) {
        $found = @(& $attempt $number)
        if ($found.Count -gt 0) { return $found }
    }
    return @()
}
