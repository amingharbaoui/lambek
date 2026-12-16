function Get-LambekLanguageScore {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Tokens,

        # The text as it was typed, with its accents: a letter a language does not write is evidence against it
        [string] $Text,

        # And what the forms of each language know of the words no small words hold (for the readers of general rules
        # and the language of a chat; the router was measured without it)
        [switch] $Forms,

        # And, with the forms and the text, how likely each language writes the words as typed, instead (see
        # Get-LambekLanguage)
        [switch] $Letters
    )

    # Matrix Language Frame (Myers-Scotton): the small words of grammar (articles, prepositions, pronouns) come from the
    # language that frames the sentence, the content words may come from another. A small word counts two, any other
    # word of the language one; words every language shares count for none of them
    # (with the letters, the language the chat is in counts too: Get-LambekLanguageLikelihood)
    $key = "languages`n$([bool] $Forms)`n$([bool] $Letters)`n$(if ($Letters) { $script:LanguageHint })`n" + ($Tokens -join "`n") + "`n" + $Text
    $kept = $null
    if ($script:ReadCache.TryGetValue($key, [ref] $kept)) { return $kept }
    # With the forms, the letters and the text as typed: how likely each language writes the words of the sentence, as
    # written, in log10 (Get-LambekLanguageLikelihood); a point is then ten times more likely. Nothing to read (only
    # names): the small words below, as without them
    if ($Forms -and $Letters -and $Text) {
        $likely = Get-LambekLanguageLikelihood -Text $Text
        if ($likely) { $script:ReadCache[$key] = $likely; return $likely }
    }
    $lower = @($Tokens | ForEach-Object { $_.ToLowerInvariant() })
    $languages = @(Get-LambekAvailableLanguage)
    $lexicons = @{}
    foreach ($language in $languages) { $lexicons[$language] = Get-LambekLexicon -Language $language }
    $scores = [ordered]@{}
    foreach ($language in $languages) { $scores[$language] = 0 }
    # (with the forms, the small words each language writes, learned from its treebanks, are small words of it too: "y"
    # is Spanish as much as French, whatever a list written by hand forgot; the router was measured without them)
    $learned = @{}
    foreach ($language in $(if ($Forms) { $languages })) { $learned[$language] = Get-LambekLearnedSmallWord -Language $language }
    $speaks = { param($language, $token) $lexicons[$language].Signals.Contains($token) -or ($learned.Count -gt 0 -and $learned[$language].Contains($token)) }
    foreach ($token in $lower) {
        $in = @($languages | Where-Object { & $speaks $_ $token })
        if ($in.Count -eq 0 -or $in.Count -eq $languages.Count) { continue }
        foreach ($language in $in) {
            $weight = 1
            if ($lexicons[$language].StopWords.Contains($token) -or $lexicons[$language].GrammarWords.Contains($token)) { $weight = 2 }
            elseif ($learned.Count -gt 0 -and $learned[$language].Contains($token)) { $weight = 2 }
            $scores[$language] += $weight
        }
    }
    # And, among the languages the small words put within one of the best, what each forms model knows of the words
    # none of these hold: a word its treebanks write often is evidence for its language, one they write ten times less
    # often, or never and its lexicon does not hold, costs a point, as a word of another language does above, never more
    # ("ningun perro come hierba" is Spanish whatever "come" says in Italian). The languages further behind lose that
    # point too, so they stay behind; names, numbers and signs say nothing, a word no model knows says nothing either.
    # A sentence with no small word at all is told apart by these words alone ("trois chiens aboient": a number, then
    # two words only French writes)
    $known = @{}
    $first = ($scores.Values | Measure-Object -Maximum).Maximum
    if ($Forms -and $lower.Count -gt 0) {
        foreach ($language in $languages) {
            if ($scores[$language] -lt $first - 2) { continue }
            $counts = Get-LambekWrittenWord -Language $language
            if ($counts -and $counts.Counts.Total -gt 0) { $known[$language] = $counts }
        }
    }
    if ($known.Count -gt 1) {
        # (a name says nothing of the language: a word typed with a capital that the texts of some language write as a
        # name, "Ivan", known to English as a name and not to Dutch, is no English)
        $names = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        if ($Text) {
            foreach ($typed in @([regex]::Matches($Text, '\p{Lu}[\p{L}]*') | ForEach-Object Value)) {
                foreach ($language in $known.Keys) {
                    $written = $known[$language].PSObject.Properties['Letters']
                    if ($written -and $written.Value -and $written.Value.IsName($typed)) { [void] $names.Add((ConvertTo-LambekNormalizedText -Text $typed).ToLowerInvariant()); break }
                }
            }
        }
        foreach ($token in $lower) {
            if ($names.Contains($token)) { continue }
            # (a word the small words of some language hold has said its language above: each word speaks once)
            if (@($languages | Where-Object { & $speaks $_ $token }).Count -gt 0) { continue }
            $likely = @{}
            foreach ($language in $known.Keys) {
                $count = $known[$language].Counts.Count($token)
                # (a word the lexicon holds and the treebanks never wrote: as if written half a time)
                $weight = $(if ($count -gt 0) { [double] $count } elseif ($known[$language].Lexicon.Contains($token)) { 0.5 } else { 0.0 })
                if ($weight -gt 0) { $likely[$language] = [math]::Log10($weight / $known[$language].Counts.Total) }
            }
            if ($likely.Count -eq 0) { continue }
            $top = ($likely.Values | Measure-Object -Maximum).Maximum
            foreach ($language in $languages) {
                $behind = $(if ($likely.ContainsKey($language)) { $top - $likely[$language] } else { 1.0 })
                $scores[$language] -= [math]::Min(1.0, $behind)
            }
        }
    }
    # A word written with a letter a language never writes ("a" with a grave accent is no English) counts two against
    # it: the letters of each language come from the texts it was learned from (its word counts), none written here; a
    # language without them is left as it is. Only a word some language knows is such evidence: a name or a word cut
    # in two ("Les Miserab les") says nothing of the language of the sentence
    if ($Text) {
        $alphabets = @{}
        foreach ($language in $languages) {
            $counted = Get-LambekWordCount -Language $language
            if ($counted) {
                if ($null -eq $script:Alphabets) { $script:Alphabets = @{} }
                if (-not $script:Alphabets.ContainsKey($language)) { $script:Alphabets[$language] = [System.Collections.Generic.HashSet[char]]::new([char[]] $counted.Counts.Alphabet(0.9999)) }
                $alphabets[$language] = $script:Alphabets[$language]
            }
        }
        $plain = $Text -replace '"[^"]*"|\u00AB[^\u00BB]*\u00BB|\u201C[^\u201D]*\u201D', ' '
        $plain = $plain -replace '(?i)\b[a-z]:[\\/]\S*|\\\\\S+|(?<!\w)/\S+|https?://\S+', ' '
        foreach ($word in [regex]::Matches($plain.Normalize([Text.NormalizationForm]::FormC).ToLowerInvariant(), '\p{L}+')) {
            $bare = ConvertTo-LambekNormalizedText -Text $word.Value
            if (-not @($languages | Where-Object { $lexicons[$_].Signals.Contains($bare) })) { continue }
            foreach ($language in $alphabets.Keys) {
                if (@($word.Value.ToCharArray() | Where-Object { -not $alphabets[$language].Contains($_) }).Count -gt 0) { $scores[$language] -= 2 }
            }
        }
    }
    $script:ReadCache[$key] = $scores
    return $scores
}
