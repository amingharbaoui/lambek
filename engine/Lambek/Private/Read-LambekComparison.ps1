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
