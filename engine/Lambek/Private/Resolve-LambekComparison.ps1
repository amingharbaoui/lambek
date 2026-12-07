function Resolve-LambekComparison {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # One compared with another, and what follows of it, exactly: "Rex est plus grand que Max", "Max est plus grand que
    # Tom", "Rex est-il plus grand que Tom ?" -> yes, and why; "Tom est-il plus grand que Rex ?" -> no, and why. Being
    # more of something than another goes on (what is more than one that is more than a third is more than the third)
    # and never back (what is more than another is not less than it). Read by the tags of the forms model of each
    # language and the words it learned for "more", "less" and "than" (Dialogue.General.Comparing); every
    # sentence of the message must read as one, or nothing is taken
    if ($Text -notmatch '\p{L}') { return $null }
    $detected = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms -Letters
    $languages = @(@($detected) + @(Get-LambekAvailableLanguage | Where-Object { $_ -ne $detected } | Sort-Object))
    foreach ($language in $languages) {
        if (-not (Get-LambekComparisonWord -Language $language)) { continue }
        $sentences = @(Split-LambekCategorySentence -Text $Text -Language $language)
        if ($sentences.Count -eq 0) { continue }
        $items = [System.Collections.Generic.List[object]]::new()
        $read = 0
        foreach ($sentence in $sentences) {
            # (read with its commas when they are all it has more: "Rex, Max et Paul" are three)
            $words = $sentence.Text
            $marked = (("$($sentence.Original)" -replace '[.!?;]+\s*$', '') -replace "^[\p{Po}-['\u2019]]+", '').Trim()
            if ($marked -match ',' -and (($marked -replace ',', ' ') -replace '\s+', ' ').Trim() -ceq $words) { $words = $marked }
            $correction = [bool] ($sentence.PSObject.Properties['Correcting'] -and $sentence.Correcting)
            $pairs = @(Read-LambekComparison -Sentence $words -Language $language -Question:$sentence.Question -Told:$correction | Where-Object { $_ })
            if ($pairs.Count -eq 0) { break }
            foreach ($pair in $pairs) { $items.Add([pscustomobject]@{ Sentence = $sentence; Item = $pair }) }
            $read++
        }
        if ($read -ne $sentences.Count) { continue }
        $items = $items.ToArray()
        return Resolve-LambekComparisonMessage -Items $items -Language $language
    }
    return Resolve-LambekComparisonDegree -Text $Text
}

function Resolve-LambekComparisonDegree {
    param([string] $Text)

    # What one is, from one it is more so than: "Max est grand", "Rex est plus grand que Max": "Rex est-il grand ?" ->
    # yes. One is so when it is more so than one that is, and not so when it is less so than one that is not (being
    # so is being so beyond some point, the same for both). Only a question alone, about one named, of one word said
    # of it; what was told of that one itself is left to the reasoning on kinds
    # (in the language the question reads in where something was told compared so, the one it seems in first)
    $first = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text) -Text $Text -Forms -Letters
    $detected = $null
    foreach ($language in @(@($first) + @(Get-LambekAvailableLanguage | Where-Object { $_ -ne $first } | Sort-Object))) {
        if (-not $language -or -not (Get-LambekComparisonWord -Language $language)) { continue }
        $sentences = @(Split-LambekCategorySentence -Text $Text -Language $language)
        if ($sentences.Count -ne 1 -or -not $sentences[0].Question) { continue }
        $known = @(Get-LambekComparisonKnown -Language $language)
        if ($known.Count -eq 0) { continue }
        $ask = Read-LambekCategorySentence -Sentence $sentences[0].Text -Language $language -Question
        if (-not $ask -or $ask.Kind -ne 'askis' -or -not $ask.Individual -or $ask.Verb -or $ask.Quantifier) { continue }
        $atoms = @($ask.Predicate.Atoms)
        if ($atoms.Count -ne 1) { continue }
        # (the word as the reasoning on kinds keeps it, "op:fast" for one its dictionary does not know apart)
        $atom = "$($atoms[0])"
        $of = $atom -replace '^op:', ''
        # (and what was compared with its contrary: "plus petit" for "grand")
        $others = @(Get-LambekContraryOf -Word $of -Language $language)
        $compared = @($known | Where-Object { $_.Item.Of -eq $of -or $_.Item.Of -in $others })
        if ($compared.Count -gt 0) { $detected = $language; break }
    }
    if (-not $detected) { return $null }
    $who = "$($ask.Individual.Key)"
    $said = @(Get-LambekCategoryKnown -Language $detected | Where-Object {
            $_.Item.Kind -in 'is', 'isnot' -and $_.Item.Individual -and -not ($_.Item.PSObject.Properties['Default'] -and $_.Item.Default) -and
            @($_.Item.Predicate.Atoms).Count -eq 1 -and "$(@($_.Item.Predicate.Atoms)[0])" -eq $atom
        })
    if (@($said | Where-Object { "$($_.Item.Individual.Key)" -eq $who }).Count -gt 0) { return $null }
    # (the shortest way: to one said to be so, or from one said not to be)
    $ways = [System.Collections.Generic.List[object]]::new()
    foreach ($one in $said) {
        $other = "$($one.Item.Individual.Key)"
        $path = $(if ($one.Item.Kind -eq 'is') { Find-LambekComparisonPath -Known $compared -Of $of -From $who -To $other -Language $detected } else { Find-LambekComparisonPath -Known $compared -Of $of -From $other -To $who -Language $detected })
        if ($path) { $ways.Add([pscustomobject]@{ Kind = $one.Item.Kind; Path = $path; Said = $one }) }
    }
    $yes = @($ways | Where-Object Kind -EQ 'is' | Sort-Object { @($_.Path).Count } | Select-Object -First 1)
    $no = @($ways | Where-Object Kind -EQ 'isnot' | Sort-Object { @($_.Path).Count } | Select-Object -First 1)
    # (both: what was told cannot all be true, and that is for the reasoning on kinds to say)
    if (($yes.Count -gt 0) -eq ($no.Count -gt 0)) { return $null }
    $found = $(if ($yes.Count -gt 0) { $yes[0] } else { $no[0] })
    $shape = $(if ($yes.Count -gt 0) { 'is' } else { 'isnot' })
    $data = (Get-LambekCategoryVocabulary -Language $detected).Data
    # (said as the answers on kinds are: "Oui : Rex est grand.", "Nein.")
    $template = "$($data[$(if ($shape -eq 'is') { 'Yes' } else { 'No' })])"
    $sentence = Get-LambekCategorySentence -Item $ask -Shape $shape -Language $detected
    if (-not $template -or (-not $sentence -and $template -match '\{0\}')) { return $null }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(($template -f $sentence))
    if ($data['Because']) { $lines.Add($data['Because']) }
    $steps = @(Select-LambekComparisonOnce -Items @($found.Path) -Key { param($s) "$($s.Fact.Joined)|$($s.Fact.Text)|$(Get-LambekComparisonForm -Item $s.Item)" })
    $facts = @(@($steps | ForEach-Object { $_.Fact }) + @($found.Said.Fact))
    $shown = @{}
    foreach ($fact in $facts) {
        $line = "- $(Format-LambekFact -Fact $fact -Language $detected -Register 'vous' -Bare)"
        if (-not $shown.ContainsKey($line)) { $shown[$line] = $true; $lines.Add($line) }
    }
    # (a contrary the way goes through, said after what was told, from the dictionaries named)
    $contraries = @(Get-LambekComparisonContrary -Path $steps -Language $detected)
    foreach ($one in $contraries) { $lines.Add((Format-LambekComparisonContrary -Contrary $one -Language $detected)) }
    # (each step as the checker reads it, of the word asked; one told with the contrary, as it was told)
    Set-LambekLastProof -Facts $facts -Conclusion @(Get-LambekCategoryConclusion -Item $ask -Shape $shape) `
        -Forms @(@($steps | ForEach-Object { if ($_.PSObject.Properties['Turned']) { Get-LambekComparisonStepForm -Step $_ } else { (Get-LambekComparisonForm -Item $_.Item) -replace '^compare\((more|notmore|atleast|notatleast)\|[^|]*\|', "compare(`$1|$atom|" } }) + @("category($(Get-LambekCategorySignature -Item $found.Said.Item))")) `
        -Assumed @($contraries | ForEach-Object { $_.Form }) -AssumedFrom @($contraries | ForEach-Object { $_.From })
    return [pscustomobject]@{ Language = $detected; Reply = ($lines -join "`n"); Facts = @() }
}

function Select-LambekComparisonOnce {
    param([object[]] $Items, [scriptblock] $Key)

    # Each once, in the order they came: a sentence of several said back once, a thing told listed once
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($item in $Items) { if ($seen.Add("$(& $Key $item)")) { $item } }
}

function Get-LambekComparisonWord {
    param([string] $Language)

    # The words of a language that say more, less and than (Dialogue.General.Comparing), and the two that say as much
    # ("aussi ... que", "as ... as": As and Like), and the adjectives said in their comparative by themselves, which
    # the treebanks do not mark so ("maior", "meilleur": Comparatives); nothing when it has none
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    $general = $(if ($dialogue -and $dialogue['General']) { $dialogue['General'] } else { $null })
    if (-not $general -or -not $general.Contains('Comparing')) { return $null }
    $words = $general['Comparing']
    if (-not $words -or -not $words['Than'] -or @($words['Than']).Count -eq 0) { return $null }
    $plain = { param($list) @(@($list) | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" }) }
    $get = { param($key) $(if ($words.Contains($key)) { & $plain $words[$key] } else { @() }) }
    return [pscustomobject]@{ More = (& $plain $words['More']); Less = (& $plain $words['Less']); Than = (& $plain $words['Than']); As = @(& $get 'As'); Like = @(& $get 'Like'); Comparatives = @(& $get 'Comparatives') }
}

function Read-LambekComparison {
    param(
        [string] $Sentence,
        [string] $Language,
        [switch] $Question,
        # (read again without the words that say not, for one told not more: Read-LambekComparisonDenied)
        [switch] $Denied,
        # (told, even with its verb first: what a correction says after the words that take back, "nein, eigentlich
        # ist Max ...", or a thing told kept)
        [switch] $Told
    )

    # "Rex est plus grand que Max", "Rex is taller than Max", "ist Rex groesser als Max?": who is more, who is less, and
    # of what (the lemma of the adjective). Asked with the verb first ("is Rex taller than Max") or after it
    # ("Rex est-il plus grand que Max"); one said with "moins" or "less" is the other way round. Nothing when the
    # sentence says not, or when either side is not one named.
    # One thing done before or after another, or on a day counted from today, is read here too
    # (Read-LambekComparisonTime): "Rex est arrive avant Max", "Rex est arrive hier"
    $timed = Read-LambekComparisonTime -Sentence $Sentence -Language $Language -Question:$Question
    if ($timed) { return $timed }
    $words = Get-LambekComparisonWord -Language $Language
    $model = Get-LambekFormModel -Language $Language
    $logic = Get-LambekLogicWord -Language $Language
    if (-not $words -or -not $model -or -not $logic) { return $null }
    # (asked as the language asks before the sentence, "est-ce que", "est-ce qu'": what follows is asked)
    $text = ($Sentence.Trim() -replace '^\p{P}+', '' -replace '\p{P}+$', '')
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    $lead = $(if ($dialogue -and $dialogue['General']) { "$($dialogue['General']['Inverted'])" } else { '' })
    if ($lead) {
        $parts = @(($lead -replace '-', ' ') -split '\s+' | Where-Object { $_ } | ForEach-Object { [regex]::Escape($_) })
        $last = $parts[-1]
        $pattern = '(?i)^' + ((@($parts | Select-Object -SkipLast 1) + @("$($last.Substring(0, $last.Length - 1))(?:$($last.Substring($last.Length - 1))\s+|['\u2019])")) -join '[\s-]+')
        $match = [regex]::Match($text, $pattern)
        if ($match.Success) { $text = $text.Substring($match.Length).Trim(); $Question = $true }
    }
    $tokens = [System.Collections.Generic.List[string]]::new()
    # (a comma after a word ends one named of several: kept apart from the word, by its place)
    $commas = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($word in @($text -split '\s+' | Where-Object { $_ })) {
        $token = $word.TrimEnd(',')
        if (-not $token) { continue }
        if ($token.Length -lt $word.Length) { [void] $commas.Add($tokens.Count) }
        # (a pronoun after the verb, joined to it, is the one asked of said again: "est-il" is "est")
        $cut = [regex]::Match($token, '^(?<verb>\p{L}+)-(?:t-)?(?<pronoun>\p{L}+)$')
        if ($cut.Success) {
            $tags = $null
            if ($model.Tags.TryGetValue($cut.Groups['pronoun'].Value.ToLowerInvariant(), [ref] $tags) -and @($tags | Where-Object { "$_".StartsWith('PRON|') }).Count -gt 0) { $tokens.Add($cut.Groups['verb'].Value); continue }
        }
        # (the elided "than", "qu'": a word of its own)
        $elided = [regex]::Match($token, "^(?<than>\p{L}+['\u2019])(?<rest>\p{L}.*)$")
        if ($elided.Success -and (ConvertTo-LambekNormalizedText -Text $elided.Groups['than'].Value.TrimEnd("'", [char] 0x2019)) -in $words.Than) {
            $tokens.Add($elided.Groups['than'].Value.TrimEnd("'", [char] 0x2019)); $tokens.Add($elided.Groups['rest'].Value); continue
        }
        $tokens.Add($token)
    }
    $readings = @($model.Read([string[]] $tokens.ToArray()))
    if ($readings.Count -ne $tokens.Count) { return $null }
    $plain = @($tokens | ForEach-Object { ConvertTo-LambekNormalizedText -Text $_ })
    # (one told not more, "Max n'est pas plus grand que Tom", is read without the words that say not, and turned: the
    # other is at least as much; asked so, it says less than it seems, and nothing is read)
    $not = @(Get-LambekNotWord -Language $Language)
    # (the words read as the forms model cuts them too: "isn't" is "is" and "n't")
    $negative = { param($found) @($found | Where-Object { "|$($_.Feats)|" -match '\|(Polarity|PronType)=Neg\|' -or (ConvertTo-LambekNormalizedText -Text "$($_.Form)") -in $not }).Count -gt 0 }
    if ((& $negative $readings) -or (& $negative @($model.ReadText($text)))) {
        if ($Question -or $Denied) { return $null }
        return Read-LambekComparisonDenied -Sentence $text -Language $Language -Told:$Told
    }
    # (as much as another: "aussi grand que", "as tall as", "so gross wie": the word of as much, one adjective, the word
    # that comes after it; at least as much, so one may be more)
    $like = @(for ($i = 3; $i -lt $plain.Count - 1; $i++) { if ($plain[$i] -in $words.Like -and $plain[$i - 2] -in $words.As) { $i } })
    $equal = $like.Count -eq 1
    $than = @(if ($equal) { $like } else { for ($i = 0; $i -lt $plain.Count; $i++) { if ($plain[$i] -in $words.Than) { $i } } })
    if ($than.Count -ne 1 -or $than[0] -lt 2 -or $than[0] -ge $tokens.Count - 1) { return $null }
    $t = $than[0]
    # How it is compared: "plus grand", "more beautiful", or one adjective said in its comparative ("taller", "groesser")
    $adjective = $t - 1
    $feats = "$($readings[$adjective].Feats)"
    $lemma = "$($readings[$adjective].Lemma)"
    if ("$($readings[$adjective].Upos)" -ne 'ADJ') {
        # (read otherwise in its sentence, "faster" a noun before "than": an adjective when its treebanks or its
        # dictionary say it is one, with the features and the lemma of that tag)
        $known = $null
        $listed = $model.Lexicon -and $model.Lexicon.Forms.ContainsKey($plain[$adjective]) -and @($model.Lexicon.Forms[$plain[$adjective]] | Where-Object { "$($_.Upos)" -eq 'ADJ' }).Count -gt 0
        $tags = @($(if ($model.Tags.TryGetValue($tokens[$adjective].ToLowerInvariant(), [ref] $known)) { $known | Where-Object { "$_".StartsWith('ADJ|') } }))
        # (nor given so, "shorter": an adjective said in its comparative by how its letters end, when what it is made
        # from is an adjective its treebanks saw, "short")
        $made = @()
        if (-not $listed -and $tags.Count -eq 0) {
            $made = @(@($model.Analyze($tokens[$adjective].ToLowerInvariant())) | Where-Object {
                    $base = $null
                    "$($_.Upos)" -eq 'ADJ' -and "|$($_.Feats)|" -match '\|Degree=Cmp\|' -and "$($_.Lemma)" -and "$($_.Lemma)" -ne $tokens[$adjective].ToLowerInvariant() -and
                    $model.Tags.TryGetValue("$($_.Lemma)".ToLowerInvariant(), [ref] $base) -and @($base | Where-Object { "$_".StartsWith('ADJ|') }).Count -gt 0
                } | Select-Object -First 1)
            if ($made.Count -eq 0) { return $null }
            $feats = "$($made[0].Feats)"
            $lemma = "$($made[0].Lemma)"
        }
        elseif ($tags.Count -gt 0) {
            $feats = "$($tags[0])".Substring(4)
            $lemma = $model.LemmaFor($tokens[$adjective], "$($tags[0])")
        }
        elseif ($listed) { $lemma = "$(@($model.Lexicon.Forms[$plain[$adjective]] | Where-Object { "$($_.Upos)" -eq 'ADJ' })[0].Lemma)" }
    }
    $more = $null
    $start = $adjective
    if ($equal) { $more = $true; $start = $adjective - 1 }
    elseif ($plain[$adjective - 1] -in $words.More) { $more = $true; $start = $adjective - 1 }
    elseif ($plain[$adjective - 1] -in $words.Less) { $more = $false; $start = $adjective - 1 }
    elseif ("|$feats|" -match '\|Degree=Cmp\|') { $more = $true }
    elseif ($plain[$adjective] -in $words.Comparatives) { $more = $true }
    # (or read as one more in other sentences: an adjective right before "than" that its treebanks saw, or its letters
    # make, in the comparative, read here without it, "Nils dicker als Rex")
    if ($null -eq $more -and "$($readings[$adjective].Upos)" -eq 'ADJ') {
        $form = $tokens[$adjective].ToLowerInvariant()
        $known = $null
        $compared = @(@($(if ($model.Tags.TryGetValue($form, [ref] $known)) { $known | Where-Object { "$_".StartsWith('ADJ|') -and "|$_|" -match '\|Degree=Cmp\|' } })) | Select-Object -First 1)
        if ($compared.Count -gt 0) { $more = $true; $lemma = $model.LemmaFor($form, "$($compared[0])") }
        else {
            $made = @(@($model.Analyze($form)) | Where-Object { "$($_.Upos)" -eq 'ADJ' -and "|$($_.Feats)|" -match '\|Degree=Cmp\|' -and "$($_.Lemma)" -eq "$($readings[$adjective].Lemma)" } | Select-Object -First 1)
            if ($made.Count -gt 0) { $more = $true }
        }
    }
    if ($null -eq $more) { return $null }
    $lemma = ConvertTo-LambekNormalizedText -Text "$(if ($lemma) { $lemma } else { $tokens[$adjective] })"
    if (-not $lemma) { return $null }
    # The copula, and who is compared: before it when told, after it when it is asked first
    $isCopula = { param($i) $i -ge 0 -and "$($readings[$i].Lemma)".ToLowerInvariant() -in $logic.Copulas }
    $asking = $Question
    $copula = $null
    if (& $isCopula 0) { $copula = 0; $asking = -not $Told; $who = @($tokens[1..($start - 1)]) }
    else {
        $copula = $start - 1
        if (-not (& $isCopula $copula)) { return $null }
        $who = @($tokens[0..($copula - 1)])
    }
    if ($who.Count -eq 0) { return $null }
    $other = @($tokens[($t + 1)..($tokens.Count - 1)])
    # Each side one named, or several joined by the word that says both ("Rex et Max sont plus grands que Tom"): one
    # compared with one for each two, the sentence kept whole. A word of the sentence read as a name or a thing by its
    # tags is one even when the dictionary does not know it ("the XR-200")
    $lemmas = @{}
    foreach ($reading in $readings) {
        if ("$($reading.Upos)" -notin 'NOUN', 'ADJ', 'PROPN' -or -not $reading.Lemma) { continue }
        $lemmas[(ConvertTo-LambekNormalizedText -Text "$($reading.Form)")] = ConvertTo-LambekNormalizedText -Text "$($reading.Lemma)"
    }
    $and = @(Get-LambekConjunctionWord -Language $Language | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
    $side = {
        param([int] $from, [int] $to)
        $parts = [System.Collections.Generic.List[string]]::new()
        $part = [System.Collections.Generic.List[string]]::new()
        for ($i = $from; $i -le $to; $i++) {
            if ((ConvertTo-LambekNormalizedText -Text $tokens[$i]) -in $and) { $parts.Add(($part -join ' ')); $part.Clear(); continue }
            $part.Add($tokens[$i])
            if ($commas.Contains($i)) { $parts.Add(($part -join ' ')); $part.Clear() }
        }
        $parts.Add(($part -join ' '))
        $found = [System.Collections.Generic.List[object]]::new()
        foreach ($text in $parts) {
            $one = $(if ($text) { ConvertTo-LambekCategoryIndividual -Text $text -Language $Language -Lemmas $lemmas })
            if (-not $one) { return , @() }
            $found.Add($one)
        }
        , $found.ToArray()
    }
    $first = $(if ($copula -eq 0) { 1 } else { 0 })
    $ones = & $side $first ($first + $who.Count - 1)
    $twos = & $side ($t + 1) ($tokens.Count - 1)
    if ($ones.Count -eq 0 -or $twos.Count -eq 0) { return $null }
    $keys = @(@($ones) + @($twos) | ForEach-Object { "$($_.Key)" })
    if (@($keys | Select-Object -Unique).Count -ne $keys.Count) { return $null }
    $verb = $(if ($copula -eq 0 -and $asking) { $tokens[$copula].ToLowerInvariant() } else { $tokens[$copula] })
    $written = { param([int] $from, [int] $to) @(for ($i = $from; $i -le $to; $i++) { "$($tokens[$i])$(if ($commas.Contains($i) -and $i -lt $to) { ',' })" }) }
    $who = & $written $first ($first + $who.Count - 1)
    $other = & $written ($t + 1) ($tokens.Count - 1)
    foreach ($one in $ones) {
        foreach ($two in $twos) {
            [pscustomobject]@{
                Kind    = $(if ($asking) { 'askcompare' } else { 'compare' })
                Of      = $lemma
                Greater = $(if ($more) { $one } else { $two })
                Smaller = $(if ($more) { $two } else { $one })
                # (said again with the words of the sentence: the one, the verb, how, than, the other)
                Said    = ((@($who) + @($verb) + @($tokens[$start..$t]) + @($other)) -join ' ')
                # (and the other way round, for an answer no: "Rex est plus grand que Tom" when "Tom" was asked of)
                Back    = ((@($other) + @($verb) + @($tokens[$start..$t]) + @($who)) -join ' ')
                Several = ($ones.Count * $twos.Count) -gt 1
                # (as much as: at least as much, "atleast")
                Equal   = $equal
            }
        }
    }
}

function Read-LambekComparisonDenied {
    param([string] $Sentence, [string] $Language, [switch] $Told)

    # One told not more than another, read as what is so: "Max n'est pas plus grand que Tom" is "Tom est au moins aussi
    # grand que Max"; "Max n'est pas aussi grand que Tom", "Tom est plus grand que Max". Read with the words of the
    # sentence that say not taken out (each word the forms model reads with Polarity=Neg, or the word learned for "not";
    # "n'", "pas"), as one compared with another; then the two turned, and as much turned into more and more into as
    # much. Said back as it was said (Said). Nothing for a time ("pas avant"), or when it does not read
    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $null }
    $not = @(Get-LambekNotWord -Language $Language)
    $readings = @($model.ReadText($Sentence))
    $kept = [System.Collections.Generic.List[string]]::new()
    $saidNot = [System.Collections.Generic.List[string]]::new()
    $denied = 0
    $glued = $false
    foreach ($reading in $readings) {
        $form = "$($reading.Form)"
        if ("|$($reading.Feats)|" -match '\|(Polarity|PronType)=Neg\|' -or (ConvertTo-LambekNormalizedText -Text $form) -in $not) { $denied++; $saidNot.Add($form); continue }
        # (a word cut off before the next one, "qu'", is written joined to it)
        if ($glued -and $kept.Count -gt 0) { $kept[$kept.Count - 1] += $form }
        else { $kept.Add($form) }
        $glued = $form -match "['\u2019]$"
    }
    if ($denied -lt 1 -or $denied -gt 2) { return $null }
    $said = ($Sentence.Trim() -replace '\p{P}+$', '').Trim()
    $items = @(Read-LambekComparison -Sentence ($kept -join ' ') -Language $Language -Denied -Told:$Told | Where-Object { $_ })
    if ($items.Count -eq 0 -or @($items | Where-Object { $_.Kind -ne 'compare' -or "$($_.Of)".StartsWith('time:') }).Count -gt 0) { return $null }
    # (told with its verb first, after the words that take back, "ist Max nicht groesser als Tom": said as a sentence
    # alone says it, the words that say not after the verb, "Max ist nicht groesser als Tom")
    $first = @($kept)[0]
    $alone = @("$($items[0].Said)" -split '\s+')
    $verbAt = [Array]::IndexOf($alone, $first)
    if ($Told -and $verbAt -gt 0 -and $saidNot.Count -eq 1) { $said = (@($alone[0..$verbAt]) + @($saidNot) + @($alone | Select-Object -Skip ($verbAt + 1))) -join ' ' }
    foreach ($item in $items) {
        $equal = [bool] ($item.PSObject.Properties['Equal'] -and $item.Equal)
        [pscustomobject]@{
            Kind    = 'compare'
            Of      = $item.Of
            Greater = $item.Smaller
            Smaller = $item.Greater
            Said    = $said
            Back    = $said
            Several = $item.Several
            Equal   = -not $equal
            Denied  = $true
        }
    }
}

function Get-LambekComparisonForm {
    param([pscustomobject] $Item, [switch] $Not)

    # The shape the checker reads: compare(more|grand|name:rex|name:max), "notmore" for what is not more; as much as,
    # compare(atleast|grand|name:rex|name:max), "notatleast"; one done on a day, date(time:arriver|name:rex|2026-10-18)
    if ($Item.Kind -in 'dated', 'askdated') { return "date($($Item.Of)|$($Item.Who.Key)|$($Item.Day))" }
    $how = $(if ($Item.PSObject.Properties['Equal'] -and $Item.Equal) { 'atleast' } else { 'more' })
    return "compare($(if ($Not) { "not$how" } else { $how })|$($Item.Of)|$($Item.Greater.Key)|$($Item.Smaller.Key))"
}

function Get-LambekComparisonKnown {
    param([string] $Language)

    # What was told, here and before, read as one compared with another
    $told = @((Get-LambekTold).ToArray())
    $here = @($told | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
    $before = @((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $here })
    foreach ($fact in @($before) + @($told)) {
        if ("$($fact.Language)" -ne $Language -or -not $fact.Text) { continue }
        if ($fact.PSObject.Properties['Replaced'] -and $fact.Replaced) { continue }
        # (what was kept as a thing one is, or a rule about kinds, says no one is more than another)
        if ($fact.PSObject.Properties['Core'] -and "$($fact.Core)".StartsWith('category(')) { continue }
        # (one done on a day is read as it was kept, with its day: "hier" said on the day it was told)
        $dated = $(if ($fact.PSObject.Properties['Core']) { [regex]::Match("$($fact.Core)", '^date\((?<of>[^|()]+)\|(?<who>[^|()]+)\|(?<day>[^|()]+)\)') })
        if ($dated -and $dated.Success) {
            [pscustomobject]@{ Fact = $fact; Item = [pscustomobject]@{ Kind = 'dated'; Of = $dated.Groups['of'].Value; Who = [pscustomobject]@{ Key = $dated.Groups['who'].Value }; Day = $dated.Groups['day'].Value; Said = "$($fact.Text)"; Several = $false } }
            continue
        }
        foreach ($read in @(Read-LambekComparison -Sentence (("$($fact.Text)".Trim()) -replace '[.!;]+\s*$', '') -Language $Language -Told | Where-Object { $_ })) {
            # (a sentence of several kept once for each two: each read back as the two it was kept for)
            if ($read.Kind -ne 'compare') { continue }
            if ($fact.PSObject.Properties['Core'] -and "$($fact.Core)".StartsWith('compare(') -and "$($fact.Core)" -ne "$(Get-LambekComparisonForm -Item $read)|") { continue }
            [pscustomobject]@{ Fact = $fact; Item = $read }
        }
    }
}

function Get-LambekAntonym {
    param([string] $Language)

    # The adjectives of a language that say the contrary of each other, learned (tools/Learn-LambekAntonyms.ps1,
    # Data/Forms/<language>.antonyms: two sources agreeing, each the only contrary of the other but for words of one
    # meaning): "petit" for "grand" and "grand" for "petit"; "small" for "big" and "large", which mean the same (All);
    # and the sources named; loaded once, nothing when there are none
    if ($null -eq $script:LearnedAntonyms) { $script:LearnedAntonyms = @{} }
    if ($script:LearnedAntonyms.ContainsKey($Language)) { return $script:LearnedAntonyms[$Language] }
    $pairs = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
    $all = [System.Collections.Generic.Dictionary[string, string[]]]::new([StringComparer]::Ordinal)
    $add = { param($a, $b) if ($all.ContainsKey($a)) { $all[$a] = [string[]] @(@($all[$a]) + $b) } else { $all[$a] = [string[]] @($b) } }
    $sources = [System.Collections.Generic.List[string]]::new()
    $english = ''
    $through = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $path = Join-Path $PSScriptRoot "../Data/Forms/$Language.antonyms"
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        foreach ($line in [IO.File]::ReadAllLines([IO.Path]::GetFullPath($path), [Text.Encoding]::UTF8)) {
            if ($line.StartsWith('#source ')) { $sources.Add(($line.Substring(8) -split ',')[0].Trim()); continue }
            if ($line.StartsWith('#english ')) { $english = ($line.Substring(9) -split ',')[0].Trim(); continue }
            if (-not $line -or $line.StartsWith('#')) { continue }
            $a, $b, $how = $line.Split("`t")
            # (a pair read through English: its sources are Wiktionary and the English wordnet)
            if ($a -and $b -and $how -eq 'english') { [void] $through.Add("$a`t$b"); [void] $through.Add("$b`t$a") }
            if ($a -and $b) {
                if (-not $pairs.ContainsKey($a)) { $pairs[$a] = $b }
                if (-not $pairs.ContainsKey($b)) { $pairs[$b] = $a }
                & $add $a $b
                & $add $b $a
            }
        }
    }
    $named = @($sources | Where-Object { $_ })
    $found = [pscustomobject]@{
        Pairs = $pairs; All = $all; Source = ($named -join ', '); Through = $through
        English = $(if ($english) { (@($named | Select-Object -First 1) + @($english)) -join ', ' } else { '' })
    }
    $script:LearnedAntonyms[$Language] = $found
    return $found
}

function Get-LambekComparisonContrary {
    param([object[]] $Path, [string] $Language)

    # The contraries a way of comparing goes through ("Rex est plus petit que Max" asked as "plus grand"): each once, as
    # the checker reads it, antonym(grand|petit) (the two in the order of their letters), and where it comes from
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($step in @($Path)) {
        if (-not $step -or -not $step.PSObject.Properties['Turned']) { continue }
        $pair = @("$($step.Item.Of)", "$($step.Turned.Of)") | Sort-Object -CaseSensitive
        $named = Get-LambekContrarySource -Word $pair[0] -Other $pair[1] -Language $Language
        $form = "antonym($($pair[0])|$($pair[1]))"
        if ($seen.Add($form)) { [pscustomobject]@{ Form = $form; Of = "$($step.Item.Of)"; Other = "$($step.Turned.Of)"; From = [pscustomobject]@{ Kind = 'dictionary'; Name = $named; Id = "$($pair[0])<>$($pair[1])" } } }
    }
}

function Format-LambekComparisonContrary {
    param([pscustomobject] $Contrary, [string] $Language)

    # What the dictionaries say, said plainly: a language that has learned no sentence for it names the two words alone
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $named = $Contrary.From.Name
    if ($data.Contains('Contrary') -and "$($data['Contrary'])") { return ($data['Contrary'] -f $Contrary.Other, $Contrary.Of, $named) }
    return "$($Contrary.Other) <> $($Contrary.Of) ($named)"
}

function Get-LambekComparisonStepForm {
    param([pscustomobject] $Step)

    # The shape the checker reads of one step of a way: as it was told, also when it was told with the contrary word
    if ($Step.PSObject.Properties['Turned']) { return Get-LambekComparisonForm -Item $Step.Turned }
    return Get-LambekComparisonForm -Item $Step.Item
}

function Find-LambekComparisonPath {
    param(
        [object[]] $Known,
        [string] $Of,
        [string] $From,
        [string] $To,
        # (more, not only as much: a way with at least one step that says more)
        [switch] $Strict,
        # (the language, whose contraries a step may be told with: "plus petit" read the other way round)
        [string] $Language
    )

    # The things told that lead from one more to another less, one after the other: what is more than one that is
    # more than a third is more than the third. The shortest way, found breadth first; nothing when there is none.
    # A step may say as much ("aussi grand que": at least as much): a way of such steps only says as much, and says
    # more as soon as one of its steps does (-Strict asks for that).
    # One done on a day before the day another did it did it before: a step of the two things told (Steps)
    $edges = [System.Collections.Generic.List[object]]::new()
    foreach ($entry in @($Known | Where-Object { $_.Item.Of -eq $Of -and $_.Item.Kind -eq 'compare' })) { $edges.Add($entry) }
    # One told more of the contrary ("Rex est plus petit que Max") is less of it, the other way round (Max is more grand
    # than Rex): a step turned, which keeps what was told (Turned)
    # (each contrary learned: "smaller" for "bigger" and for "larger")
    foreach ($contrary in @(if ($Language) { Get-LambekContraryOf -Word $Of -Language $Language })) {
        foreach ($entry in @($Known | Where-Object { $_.Item.Of -eq $contrary -and $_.Item.Kind -eq 'compare' })) {
            $turned = [pscustomobject]@{
                Kind = 'compare'; Of = $Of; Greater = $entry.Item.Smaller; Smaller = $entry.Item.Greater
                Said = $entry.Item.Said; Back = $entry.Item.Back; Several = $entry.Item.Several
                Equal = [bool] ($entry.Item.PSObject.Properties['Equal'] -and $entry.Item.Equal)
            }
            $edges.Add([pscustomobject]@{ Fact = $entry.Fact; Item = $turned; Turned = $entry.Item })
        }
    }
    # (asked before, the one of the earlier day first; asked after, the one of the later day)
    $timed = [regex]::Match($Of, '^time:(?<way>before|after):(?<done>.+)$')
    $days = @(if ($timed.Success) { $Known | Where-Object { $_.Item.Kind -eq 'dated' -and $_.Item.Of -eq "time:$($timed.Groups['done'].Value)" } })
    foreach ($early in $days) {
        foreach ($late in $days) {
            if ([string]::CompareOrdinal("$($early.Item.Day)", "$($late.Item.Day)") -ge 0 -or "$($early.Item.Who.Key)" -eq "$($late.Item.Who.Key)") { continue }
            $first = $(if ($timed.Groups['way'].Value -eq 'before') { $early } else { $late })
            $second = $(if ($timed.Groups['way'].Value -eq 'before') { $late } else { $early })
            $edges.Add([pscustomobject]@{ Fact = $early.Fact; Steps = @($early, $late); Item = [pscustomobject]@{ Kind = 'compare'; Of = $Of; Greater = $first.Item.Who; Smaller = $second.Item.Who } })
        }
    }
    # (each one reached, with whether a step that says more was on the way: "name:max|1")
    $more = { param($edge) -not ($edge.Item.PSObject.Properties['Equal'] -and $edge.Item.Equal) }
    $start = "$From|0"
    $came = @{ $start = $null }
    $queue = [System.Collections.Generic.Queue[string]]::new()
    $queue.Enqueue($start)
    while ($queue.Count -gt 0) {
        $state = $queue.Dequeue()
        $at, $flag = $state -split '\|(?=[01]$)'
        if ($at -eq $To -and ($flag -eq '1' -or -not $Strict)) {
            $path = [System.Collections.Generic.List[object]]::new()
            $step = $state
            while ($null -ne $came[$step]) { $path.Insert(0, $came[$step].Edge); $step = $came[$step].From }
            return , $path.ToArray()
        }
        foreach ($edge in @($edges | Where-Object { "$($_.Item.Greater.Key)" -eq $at })) {
            $next = "$($edge.Item.Smaller.Key)|$(if ($flag -eq '1' -or (& $more $edge)) { '1' } else { '0' })"
            if ($came.ContainsKey($next)) { continue }
            $came[$next] = [pscustomobject]@{ Edge = $edge; From = $state }
            $queue.Enqueue($next)
        }
    }
    return $null
}

function ConvertTo-LambekComparisonFact {
    param([pscustomobject] $Sentence, [pscustomobject] $Item, [string] $Language)

    # A sentence of the message, kept as a thing told, said back as it was said
    $form = Get-LambekComparisonForm -Item $Item
    # (a correction is kept without the words that take back, "non, en fait": what it says, as it said it)
    $text = $Sentence.Original
    if ($Sentence.PSObject.Properties['Correcting'] -and $Sentence.Correcting -and $Item.Said) { $text = $Item.Said }
    return [pscustomobject]@{
        Action     = 'verb:comparison'
        Parameters = [ordered]@{}
        What       = $text
        Agent      = 'other'
        Name       = ''
        Wish       = $false
        Time       = $null
        Day        = $null
        Told       = $null
        Text       = $text
        Said       = $null
        Language   = $Language
        Hash       = $null
        Negated    = $false
        Core       = "$form|"
        Form       = $form
        Joined     = $text
    }
}

function Resolve-LambekComparisonMessage {
    param([object[]] $Items, [string] $Language)

    # (one said as much as another: at least as much; more is asked a way with a step that says more, and as much is
    # gone back on only by such a way, the other way round)
    $equal = { param($item) [bool] ($item.PSObject.Properties['Equal'] -and $item.Equal) }
    $strict = { param($path) @($path | Where-Object { -not ($_.Item.PSObject.Properties['Equal'] -and $_.Item.Equal) }).Count -gt 0 }

    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    $asks = @($Items | Where-Object { $_.Item.Kind -in 'askcompare', 'askdated' })
    # (one question, the last sentence; asked of several, one for each two)
    if (@($asks | Where-Object { -not [object]::ReferenceEquals($_.Sentence, $Items[-1].Sentence) }).Count -gt 0) { return $null }
    $facts = @(foreach ($entry in $Items) { if ($entry.Item.Kind -in 'compare', 'dated') { ConvertTo-LambekComparisonFact -Sentence $entry.Sentence -Item $entry.Item -Language $Language } })
    $known = @(Get-LambekComparisonKnown -Language $Language)
    $k = 0
    $now = @(foreach ($entry in $Items) { if ($entry.Item.Kind -in 'compare', 'dated') { [pscustomobject]@{ Fact = $facts[$k]; Item = $entry.Item }; $k++ } })
    $all = @($known) + @($now)
    $lines = [System.Collections.Generic.List[string]]::new()
    # (with a capital only where the answer starts a sentence with it: "Ja. Rex ist", "Oui : le chat est")
    $model = Get-LambekFormModel -Language $Language
    $sentence = {
        param([string] $text)
        if ("$($data['Yes'])" -match '[.!?]\s*\{0\}') { return $text.Substring(0, 1).ToUpperInvariant() + $text.Substring(1) }
        $first = @($text -split '\s+')[0]
        $reading = @($(if ($model) { $model.Read([string[]] @($first)) }))
        if ($reading.Count -eq 1 -and "$($reading[0].Upos)" -ne 'PROPN') { return $text.Substring(0, 1).ToLowerInvariant() + $text.Substring(1) }
        return $text
    }
    if ($asks.Count -eq 0) {
        # Told: said back; and said at once when it goes back on what was told (more and less than the same one)
        $shape = 'Noted'
        if ($script:Incognito) { $shape += 'Here' }
        # (a sentence of several said back once)
        $once = @(Select-LambekComparisonOnce -Items $facts -Key { param($f) "$($f.Joined)" })
        $lines.Add(($say[$shape] -f (@($once | ForEach-Object { Format-LambekFact -Fact $_ -Language $Language -Register 'vous' }) -join ' ')))
        # A correction ("non, en fait Max n'est pas plus grand que Tom") takes back what was told before of the same two,
        # of the same thing or of its contrary ("plus petit"): it is replaced, the journal keeps both, and it is said;
        # then what had been concluded from it and no longer follows
        $gone = [System.Collections.Generic.List[object]]::new()
        foreach ($entry in @($now | Where-Object { $_.Item.Kind -eq 'compare' -and $_.Fact -and -not "$($_.Item.Of)".StartsWith('time:') })) {
            $correcting = $Items | Where-Object { [object]::ReferenceEquals($_.Item, $entry.Item) } | Select-Object -First 1
            if (-not ($correcting -and $correcting.Sentence.PSObject.Properties['Correcting'] -and $correcting.Sentence.Correcting)) { continue }
            $of = @($entry.Item.Of) + @(Get-LambekContraryOf -Word "$($entry.Item.Of)" -Language $Language)
            $two = @("$($entry.Item.Greater.Key)", "$($entry.Item.Smaller.Key)") | Sort-Object
            foreach ($old in @($known | Where-Object { $_.Item.Kind -eq 'compare' -and "$($_.Item.Of)" -in $of })) {
                $both = @("$($old.Item.Greater.Key)", "$($old.Item.Smaller.Key)") | Sort-Object
                if (($both -join '|') -ne ($two -join '|')) { continue }
                if (@($gone | Where-Object { [object]::ReferenceEquals($_, $old.Fact) }).Count -gt 0) { continue }
                $gone.Add($old.Fact)
                Set-LambekToldReplaced -Fact $old.Fact -By $entry.Fact
            }
        }
        if ($gone.Count -gt 0) {
            if ($data['Replaced']) { $lines.Add($data['Replaced']) }
            foreach ($fact in @(Select-LambekComparisonOnce -Items $gone.ToArray() -Key { param($f) "$($f.Joined)|$($f.Text)" })) { $lines.Add("- $(Format-LambekFact -Fact $fact -Language $Language -Register 'vous' -Bare)") }
            $all = @(@($known | Where-Object { $fact = $_.Fact; @($gone | Where-Object { [object]::ReferenceEquals($_, $fact) }).Count -eq 0 }) + @($now))
            $fallen = @(Get-LambekDerivationFallen -Gone $gone.ToArray() -Statements $null -Atoms @{} -Keys @() -Extra $now)
            Add-LambekFallenLine -Lines $lines -Fallen $fallen -Data $data
        }
        # (one done before another and after it is no clash: one may do it more than once)
        # (what a "pourquoi ?" says again: the sentences that cannot be true together, and the contraries of the dictionaries)
        $clashed = $false
        foreach ($entry in @($now | Where-Object { $_.Item.Kind -eq 'compare' -and -not "$($_.Item.Of)".StartsWith('time:') })) {
            $back = Find-LambekComparisonPath -Known $all -Of $entry.Item.Of -From "$($entry.Item.Smaller.Key)" -To "$($entry.Item.Greater.Key)" -Strict:(& $equal $entry.Item) -Language $Language
            if ($back) {
                $lines.Add($data['Clash'])
                $steps = @(Select-LambekComparisonOnce -Items @(@($back) + @($entry)) -Key { param($s) "$($s.Fact.Joined)|$($s.Fact.Text)" })
                foreach ($step in $steps) { $lines.Add("- $(Format-LambekFact -Fact $step.Fact -Language $Language -Register 'vous' -Bare)") }
                $contraries = @(Get-LambekComparisonContrary -Path $steps -Language $Language)
                $consulted = @(foreach ($one in $contraries) { Format-LambekComparisonContrary -Contrary $one -Language $Language })
                foreach ($line in $consulted) { $lines.Add($line) }
                Set-LambekLastProof -Facts @($steps | ForEach-Object { $_.Fact }) -Consulted $consulted -Verdict 'both'
                $clashed = $true
                break
            }
        }
        if (-not $clashed) { Set-LambekLastProof }
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    $ask = $asks[0].Item
    $said = ConvertTo-LambekOtherSide -Text $ask.Said -Language $Language -Register 'vous'
    if (-not $said) { $said = $ask.Said }
    $said = $said.Trim().TrimEnd('.')
    # (each thing told said once, even when the way goes through two of one sentence; a step from two days, both)
    $once = { param($path) @(Select-LambekComparisonOnce -Items @(foreach ($s in @($path)) { if ($s.PSObject.Properties['Steps']) { $s.Steps } else { $s } }) -Key { param($s) "$($s.Fact.Joined)|$($s.Fact.Text)|$(Get-LambekComparisonForm -Item $s.Item)" }) }
    $listed = {
        param($path)
        $shown = @{}
        foreach ($step in (& $once $path)) {
            $line = "- $(Format-LambekFact -Fact $step.Fact -Language $Language -Register 'vous' -Bare)"
            if (-not $shown.ContainsKey($line)) { $shown[$line] = $true; $lines.Add($line) }
        }
    }
    $proof = {
        param($path, [string[]] $concluded, [string] $verdict)
        $steps = & $once $path
        # (a contrary the way goes through: said after what was told, and kept apart, from the dictionaries named)
        $contraries = @(Get-LambekComparisonContrary -Path $steps -Language $Language)
        foreach ($one in $contraries) { $lines.Add((Format-LambekComparisonContrary -Contrary $one -Language $Language)) }
        Set-LambekLastProof -Facts @($steps | ForEach-Object { $_.Fact }) -Conclusion $concluded -Forms @($steps | ForEach-Object { Get-LambekComparisonStepForm -Step $_ }) `
            -Assumed @($contraries | ForEach-Object { $_.Form }) -AssumedFrom @($contraries | ForEach-Object { $_.From }) -Verdict $verdict
    }
    if ($asks.Count -gt 1) {
        # Asked of several at once ("Rex et Max sont-ils plus grands que Tom ?"): yes when it holds for each two, no
        # when it does not hold for one of them; otherwise it may be true or false
        $path = [System.Collections.Generic.List[object]]::new()
        $each = $true
        foreach ($entry in $asks) {
            $way = Find-LambekComparisonPath -Known $all -Of $entry.Item.Of -From "$($entry.Item.Greater.Key)" -To "$($entry.Item.Smaller.Key)" -Strict:(-not (& $equal $entry.Item)) -Language $Language
            if (-not $way) { $each = $false; break }
            foreach ($step in $way) { $path.Add($step) }
        }
        if ($each) {
            $lines.Add(($data['Yes'] -f (& $sentence $said)))
            if ($data['Because']) { $lines.Add($data['Because']) }
            $path = $path.ToArray()
            & $listed $path
            & $proof $path ([string[]] @($asks | ForEach-Object { Get-LambekComparisonForm -Item $_.Item })) 'true'
            return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
        }
        foreach ($entry in $asks) {
            $no = Find-LambekComparisonPath -Known $all -Of $entry.Item.Of -From "$($entry.Item.Smaller.Key)" -To "$($entry.Item.Greater.Key)" -Strict:(& $equal $entry.Item) -Language $Language
            if (-not $no) { continue }
            $lines.Add($data['NoShort'])
            if ($data['Because']) { $lines.Add($data['Because']) }
            & $listed $no
            & $proof $no ([string[]] @(Get-LambekComparisonForm -Item $entry.Item -Not)) 'false'
            return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
        }
        Set-LambekLastProof
        $lines.Add(($data['Unknown'] -f ($say['Quote'] -f $said)))
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    if ($ask.Kind -eq 'askdated') {
        # Done on that day: yes when it was told so; else it may be true or false (one may do a thing on many days)
        $same = @($all | Where-Object { $_.Item.Kind -eq 'dated' -and $_.Item.Of -eq $ask.Of -and "$($_.Item.Who.Key)" -eq "$($ask.Who.Key)" -and $_.Item.Day -eq $ask.Day } | Select-Object -First 1)
        if ($same.Count -gt 0) {
            $lines.Add(($data['Yes'] -f (& $sentence $said)))
            if ($data['Because']) { $lines.Add($data['Because']) }
            & $listed $same
            & $proof $same ([string[]] @(Get-LambekComparisonForm -Item $ask)) 'true'
            return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
        }
        Set-LambekLastProof
        $lines.Add(($data['Unknown'] -f ($say['Quote'] -f $said)))
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    $yes = Find-LambekComparisonPath -Known $all -Of $ask.Of -From "$($ask.Greater.Key)" -To "$($ask.Smaller.Key)" -Strict:(-not (& $equal $ask)) -Language $Language
    # (what is more than another is not less than it: the way the other way round says no; never of what is done
    # before or after another, which one may do more than once)
    $no = $(if ("$($ask.Of)".StartsWith('time:')) { $null } else { Find-LambekComparisonPath -Known $all -Of $ask.Of -From "$($ask.Smaller.Key)" -To "$($ask.Greater.Key)" -Strict:(& $equal $ask) -Language $Language })
    $verdict = Get-LambekVerdict -For ([bool] $yes) -Against ([bool] $no)
    if ($verdict -eq 'both') {
        # Both ways (Rex more than Max, and Max more than Rex): what was told contradicts itself there, neither yes nor
        # no, and both ways are said, each checked as it would be alone
        $lines.Add($data['Contradiction'])
        & $listed (@(@($yes) + @($no)))
        & $proof (@(@($yes) + @($no))) ([string[]] @((Get-LambekComparisonForm -Item $ask), (Get-LambekComparisonForm -Item $ask -Not))) 'both'
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    # (what is concluded, and what it rests on, kept so that what falls with a thing taken back can be said)
    $derive = {
        param($path, [string] $concluded, [string] $verdict)
        if ($ask.Kind -ne 'askcompare' -or -not $concluded) { return }
        Add-LambekDerivation -Item $ask -Key (Get-LambekComparisonForm -Item $ask) -Verdict $verdict -Sentence $concluded `
            -Facts @(& $once $path | ForEach-Object { $_.Fact } | Where-Object { $_ }) -Check @{ Kind = 'compare'; Ask = $ask; Language = $Language }
    }
    if ($verdict -eq 'true') {
        $lines.Add(($data['Yes'] -f (& $sentence $said)))
        if ($data['Because']) { $lines.Add($data['Because']) }
        & $listed $yes
        & $proof $yes (Get-LambekComparisonForm -Item $ask) 'true'
        & $derive $yes $said 'true'
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    if ($verdict -eq 'false') {
        # (no, said as what holds: the other is the one that is more; only "no" when what holds is not that, the other
        # only as much, or as much asked of)
        if (-not (& $equal $ask) -and (& $strict $no)) {
            $back = ConvertTo-LambekOtherSide -Text $ask.Back -Language $Language -Register 'vous'
            if (-not $back) { $back = $ask.Back }
            $lines.Add(($data['No'] -f (& $sentence $back.Trim().TrimEnd('.'))))
            & $derive $no $back.Trim().TrimEnd('.') 'false'
        }
        else { $lines.Add($data['NoShort']) }
        if ($data['Because']) { $lines.Add($data['Because']) }
        & $listed $no
        & $proof $no (Get-LambekComparisonForm -Item $ask -Not) 'false'
        return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
    }
    # (nothing told leads either way: it may be true or false, said so, whether or not anything was told of them)
    Set-LambekLastProof
    $lines.Add(($data['Unknown'] -f ($say['Quote'] -f $said)))
    return [pscustomobject]@{ Language = $Language; Reply = ($lines -join "`n"); Facts = $facts }
}

function Get-LambekContraryOf {
    param([string] $Word, [string] $Language)

    # Every contrary learned of a word ("small": "big" and "large"), none when it has none
    $found = $null
    if ((Get-LambekAntonym -Language $Language).All.TryGetValue($Word, [ref] $found)) { return [string[]] @($found) }
    return [string[]] @()
}

function Get-LambekContrarySource {
    param([string] $Word, [string] $Other, [string] $Language)

    # The sources that say two words are contraries: Wiktionary and the wordnet of the language, or, for a pair read
    # through English, Wiktionary and the English wordnet
    $learned = Get-LambekAntonym -Language $Language
    if ($learned.English -and $learned.Through.Contains("$Word`t$Other")) { return $learned.English }
    return $learned.Source
}
