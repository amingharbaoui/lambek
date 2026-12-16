function Get-LambekProposerNone {
    param(
        [System.Collections.Generic.List[object]] $Seeds,
        [LambekXorShift] $Random,
        [int] $Count,
        [int] $Variations
    )

    $languages = @(Get-LambekAvailableLanguage)
    $placeholders = [string[]] @('<path>', '<path>', '<ext>', '<num>', '<file>', '<quoted>')
    foreach ($language in $languages) {
        $lexicon = Get-LambekLexicon -Language $language

        # Words that say nothing to Lambek: from the dictionary of the language, or random letters without it
        $known = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($word in $lexicon.BaseForms.Keys) { [void] $known.Add($word); [void] $known.Add([string] $lexicon.BaseForms[$word]) }
        foreach ($pack in $script:Packs.Values) {
            if ($pack.Words.ContainsKey($language)) { foreach ($word in $pack.Words[$language].Keys) { [void] $known.Add($word) } }
            foreach ($action in $pack.Actions) { foreach ($verb in @($action.Verbs)) { [void] $known.Add($verb) } }
        }
        $noise = [System.Collections.Generic.List[string]]::new()
        $dictionary = Join-Path $script:DictionaryPath "$language.dict.gz"
        if (Test-Path -LiteralPath $dictionary -PathType Leaf) {
            foreach ($word in [LambekTransformerText]::DictionaryWords($dictionary, 600)) { if (-not $known.Contains($word)) { $noise.Add($word) } }
        }
        if ($noise.Count -eq 0) {
            for ($n = 0; $n -lt 600; $n++) {
                $letters = [char[]]::new(3 + $Random.NextInt(7))
                for ($i = 0; $i -lt $letters.Length; $i++) { $letters[$i] = [char] (97 + $Random.NextInt(26)) }
                $noise.Add([string]::new($letters))
            }
        }
        $stopWords = [string[]] @($lexicon.StopWords | Sort-Object)

        # Small talk, sums, definitions, "again", "yes": Lambek answers them itself, they are no action
        $phrases = [System.Collections.Generic.List[string]]::new()
        foreach ($name in $lexicon.Talk.Keys) { foreach ($phrase in $lexicon.Talk[$name].Phrases) { $phrases.Add(@($phrase) -join ' ') } }
        foreach ($phrase in @($lexicon.Again | Where-Object { $_ })) { $phrases.Add($phrase) }
        if ($lexicon.Define) { foreach ($phrase in @($lexicon.Define.Phrases)) { $phrases.Add("$phrase $($noise[$Random.NextInt($noise.Count)])") } }
        if ($lexicon.Calculate) { foreach ($phrase in @($lexicon.Calculate.Phrases)) { $phrases.Add("$phrase 3 + 4") } }
        foreach ($key in 'Run', 'Explain') { foreach ($word in @($lexicon.FollowUp[$key])) { $phrases.Add($word) } }
        foreach ($phrase in $phrases) {
            $words = [LambekTransformerText]::Words($phrase)
            [pscustomobject]@{ Words = $words; Label = 'none' }
            [pscustomobject]@{ Words = [LambekTransformerText]::Vary($words, $Random, $null, [string[]] @()); Label = 'none' }
        }

        # Sentences of words Lambek does not know, with some small words and sometimes a path or a number
        for ($n = 0; $n -lt [int] ($Count / $languages.Count); $n++) {
            $words = [System.Collections.Generic.List[string]]::new()
            $length = 1 + $Random.NextInt(5)
            for ($i = 0; $i -lt $length; $i++) {
                if ($stopWords.Length -gt 0 -and $Random.NextDouble() -lt 0.35) { $words.Add($stopWords[$Random.NextInt($stopWords.Length)]) }
                else { $words.Add($noise[$Random.NextInt($noise.Count)]) }
            }
            if ($Random.NextDouble() -lt 0.4) { $words.Insert($Random.NextInt($words.Count + 1), $placeholders[$Random.NextInt($placeholders.Length)]) }
            [pscustomobject]@{ Words = [string[]] $words.ToArray(); Label = 'none' }
        }

        # A sentence of a pack whose verb is a word Lambek does not know asks for nothing it knows
        foreach ($seed in $Seeds) {
            if ($seed.Language -ne $language -or @($seed.Verbs).Count -eq 0) { continue }
            for ($k = 0; $k -lt [math]::Max(1, [int] ($Variations / 8)); $k++) {
                $words = [string[]] @(foreach ($word in $seed.Words) { if ($word -in $seed.Verbs) { $noise[$Random.NextInt($noise.Count)] } else { $word } })
                [pscustomobject]@{ Words = [LambekTransformerText]::Vary($words, $Random, $null, [string[]] @()); Label = 'none' }
            }
        }
    }

    # The requests of the benchmark Lambek must not understand, with their variations
    foreach ($seed in $Seeds) {
        if ($seed.Label -ne 'none') { continue }
        for ($k = 0; $k -lt $Variations; $k++) {
            [pscustomobject]@{ Words = [LambekTransformerText]::Vary([string[]] $seed.Words, $Random, $null, [string[]] @()); Label = 'none' }
        }
    }
}
