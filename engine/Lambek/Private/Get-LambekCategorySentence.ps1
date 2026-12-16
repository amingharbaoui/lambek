function Get-LambekCategorySentence {
    param(
        [pscustomobject] $Item,
        [string] $Shape,
        [string] $Language,
        [string] $Subject = '',
        # Which shapes: the sentences of answers, or the questions Lambek asks ("Asks")
        [string] $Shapes = 'Sentences',
        # Said from the user's side, as it is kept when told: "ma soeur", "je"
        [switch] $Plain
    )

    # The sentence of an answer, made with the user's own words of the question, then said from the other side:
    # "Minou est-il noir ?" gives "Minou est noir", "suis-je mortel ?" gives "vous etes mortel". Nothing when the
    # language has no sentence for it
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $sentences = $(if ($Shapes -eq 'Imagine') { $data['Imagine']['Sentences'] } else { $data[$Shapes] })
    $who = $(if ($Subject) { $Subject } else { $Item.Written.Subject })
    $key = $Shape
    if ($Item.Verb) { $key = $(switch ($Shape) { 'is' { 'does' } 'isnot' { 'doesnot' } default { "$($Shape)do" } }) }
    elseif ($Item.PSObject.Properties['Member'] -and $Item.Member -and $Shape -in 'is', 'isnot') { $key = $(if ($Shape -eq 'is') { 'member' } else { 'notmember' }) }
    $candidates = @()
    # ("qui vole ?" is answered with its own verb: "Tweety vole", "Tweety flies")
    # ("qui vole ?" is answered with its own verb: "Tweety vole", "Tweety flies"; a language that learned no sentence
    # of its own for it says a doing the way it says any other, "Rex blaft")
    if ($Item.Kind -eq 'askwho' -and $Item.Verb -and $Shape -eq 'is') { $candidates += 'whodo' }
    if ($Item.Quantifier) { $candidates += "$key|$($Item.Quantifier)" }
    $speaker = $Item.Individual -and $Item.Individual.Key -eq 'speaker' -and -not $Subject
    if ($speaker) { $candidates += "$key|$(@($data['Speaker'])[0])" }
    if ($Shape -in 'is', 'isnot' -or $key -in 'member', 'notmember') { $candidates += $key }
    $template = $null
    foreach ($candidate in $candidates) { if ($sentences.Contains($candidate) -and "$($sentences[$candidate])") { $template = $sentences[$candidate]; break } }
    if (-not $template) { return $null }
    # (a verb that changes what is said, or helps another into a past, is said as it was, without the word the language
    # says "does" with: "Klaus can travel", not "Klaus does can travel"; "Tom has eaten"; and what says not after it:
    # "Tom has not eaten")
    if ($Item.Verb -and $key -in 'does', 'doesnot') {
        $model = Get-LambekFormModel -Language $Language
        $said = "$($Item.Written.Predicate)".Trim()
        if ($model -and $said -and $said -notmatch '\s') {
            # (read with the first word of what follows it: "can travel" is said so, "have a sensor" is not)
            $next = @("$($Item.Written.Object)".Trim() -split '\s+' | Where-Object { $_ } | Select-Object -First 1)
            $reading = @($model.Read([string[]] (@($said) + $next)))
            $support = @(Get-LambekCategorySupport -Language $Language)
            if ($next.Count -eq 1 -and $reading.Count -eq 2 -and "$($reading[0].Upos)" -eq 'AUX' -and $support.Count -gt 0 -and
                "|$($reading[1].Feats)|" -match '\|VerbForm=(Inf|Part)\|' -and
                (ConvertTo-LambekNormalizedText -Text "$($reading[0].Lemma)") -notin $support) {
                # (the words before the verb: those of the helper "does" go, the others, "not", come after it)
                $between = [regex]::Match($template, '\{0\}(?<w>.*?)\{1\}')
                if ($between.Success) {
                    $kept = @(foreach ($word in @($between.Groups['w'].Value.Trim() -split '\s+' | Where-Object { $_ })) {
                            $lemma = @($model.Read([string[]] @($word)))
                            if ($lemma.Count -eq 1 -and (ConvertTo-LambekNormalizedText -Text "$($lemma[0].Lemma)") -in $support) { continue }
                            $word
                        })
                    $template = $template.Substring(0, $between.Index) + '{0} {1}' + $(if ($kept.Count -gt 0) { ' ' + ($kept -join ' ') } else { '' }) + $template.Substring($between.Index + $between.Length)
                }
            }
        }
    }
    $object = "$($Item.Written.Object)"
    # (what is not done to takes the article the language puts after a negation, learned: "n'a pas de poils")
    if ($Item.Verb -and $key -match 'not' -and $object.Trim()) { $object = ConvertTo-LambekNegatedObject -Object $object -Language $Language }
    # (one asked about with a kind said in the plural, "Rex est-il des chiens ?", "is Rex dogs?": said of one, "Rex est
    # un chien", "Rex is a dog")
    $predicate = "$($Item.Written.Predicate)"
    # (never of several joined: "Rex et Max")
    $joined = @(Get-LambekConjunctionWord -Language $Language | Where-Object { "$_" -and " $who ".ToLowerInvariant().Contains(" $("$_".ToLowerInvariant()) ") }).Count -gt 0
    if (-not $Item.Verb -and $key -in 'is', 'isnot' -and $Item.PSObject.Properties['Individual'] -and $Item.Individual -and -not $speaker -and -not $joined) {
        $kinds = @($(if ($Item.PSObject.Properties['Predicate'] -and $Item.Predicate) { @($Item.Predicate.Atoms) | Where-Object { "$_" -and "$_" -notmatch ':' } }))
        $one = $(if ($kinds.Count -eq 1) { ConvertTo-LambekCategoryOne -Text $predicate -Language $Language -Sentence ($template -f $who, $predicate, $object) -Kind "$($kinds[0])" })
        if ($one) { $predicate = $one }
    }
    $built = $template -f $who, $predicate, $object
    foreach ($rule in @($data['Elide'])) { $built = [regex]::Replace($built, $rule[0], $rule[1]) }
    if ($Plain) { return $built }
    $turned = ConvertTo-LambekOtherSide -Text $built -Language $Language -Register 'vous'
    # (of the user, a sentence that cannot be said from the other side is not said: "ik werk", "mein Hund ist schwarz"
    # would be Lambek's)
    if (-not $turned) { if ($speaker -or (Test-LambekSaysSpeaker -Text $built -Language $Language)) { return $null } else { return $built } }
    if ($Shapes -ne 'Asks') { $turned = $turned.TrimEnd('.') }
    # (a sentence made with a small word first says it small; a name keeps its capital)
    if ($built -cmatch '^\p{Ll}') { $turned = $turned.Substring(0, 1).ToLowerInvariant() + $turned.Substring(1) }
    return $turned
}
