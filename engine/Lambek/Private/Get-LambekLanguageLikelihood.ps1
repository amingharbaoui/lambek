function Get-LambekLanguageLikelihood {
    param([string] $Text)

    # How likely each language writes the words of the sentence, as typed (with their accents), in log10: each word as
    # often as its treebanks wrote it, and one they wrote seldom or never, when another language writes it, as its
    # letters say (LambekLetters.Word), as if met 1000 times (chosen on the calibration sentences of bench/reasoning.json, where 10 to 10000 give the same
    # within one sentence in 473). Names say nothing ("Rex", "Coco"; "Ist", "Tous" and "Hunde" do count). Paths, addresses and what is
    # quoted say nothing either. $null when nothing is left to read, or a language has no forms model
    $plain = $Text -replace '"[^"]*"|\u00AB[^\u00BB]*\u00BB|\u201C[^\u201D]*\u201D', ' '
    $plain = $plain -replace '(?i)\b[a-z]:[\\/]\S*|\\\\\S+|(?<!\w)/\S+|https?://\S+|(?<!\w)~[\\/]\S*|(?<![\w.])\.[a-z0-9]{1,10}\b', ' '
    $all = @([regex]::Matches($plain.Normalize([Text.NormalizationForm]::FormC), '\p{L}+') | ForEach-Object Value)
    $languages = @(Get-LambekAvailableLanguage)
    $letters = @{}
    $lexicons = @{}
    foreach ($language in $languages) {
        $written = Get-LambekWrittenWord -Language $language
        if (-not $written -or -not $written.PSObject.Properties['Letters'] -or -not $written.Letters) { return $null }
        $letters[$language] = $written.Letters
        # (the dictionary of forms of the language the chat is in, below)
        $model = $(if ($language -eq $script:LanguageHint) { Get-LambekFormModel -Language $language })
        $lexicons[$language] = $(if ($model -and $model.Lexicon) { $model.Lexicon.Forms } else { $null })
    }
    $words = @(for ($i = 0; $i -lt $all.Count; $i++) {
            $word = $all[$i]
            # (with a capital: the first word, when some language writes it as a small word; any other, when some
            # language writes it and none as a name: German nouns, never "Tom" or "Rosa")
            if ([char]::IsUpper($word[0])) {
                if ($i -eq 0 -and @($languages | Where-Object { $letters[$_].SmallCount($word) -gt 0 }).Count -eq 0) { continue }
                if ($i -gt 0 -and @($languages | Where-Object { $letters[$_].IsName($word) }).Count -gt 0) { continue }
            }
            $word
        })
    # (a word no language writes says something only by its letters, with words some language writes beside it: alone,
    # a slip or a short way of writing, "slt", says nothing, as without the forms)
    $known = @($words | Where-Object { $word = $_; @($languages | Where-Object { $letters[$_].Count($word) -gt 0 }).Count -gt 0 })
    if ($known.Count -eq 0) { return $null }
    $scores = [ordered]@{}
    foreach ($language in $languages) {
        $sum = 0.0
        foreach ($word in $words) {
            # (in the language the chat is in, a word its treebanks never wrote but its dictionary of forms holds as
            # typed: as if written half a time, as the forms count it above. Italian learned few words from its
            # treebanks, its dictionary knows "dorme": "Rex dorme" in a chat in Italian is not Portuguese)
            $model = $letters[$language]
            # (as typed, with its accents: "deplace" is no French form, the one with an accent is)
            if ($model.Count($word) -eq 0 -and $lexicons[$language] -and $lexicons[$language].ContainsKey($word.ToLowerInvariant())) {
                $sum += [math]::Log10((0.5 + 1000 * [math]::Pow(10, $model.Letters($word))) / ($model.Total + 1000))
            }
            else { $sum += $model.Word($word, 1000) }
        }
        $scores[$language] = $sum
    }
    return $scores
}
