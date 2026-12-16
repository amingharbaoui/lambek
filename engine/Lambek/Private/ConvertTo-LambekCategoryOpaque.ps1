function ConvertTo-LambekCategoryOpaque {
    param(
        [string] $Text,
        [string] $Language,

        # What is said of one, not what is done to: kept to one thing said, with no number
        [switch] $Predicate
    )

    # What is said of one or of a kind that is no kind of thing the dictionary knows ("veulent etre de grands tenors",
    # "travel freely within Europe", "are from Sweden"), kept whole: one thing said, written with the lemma of each
    # of its words, the articles left out, so that "veut etre un grand tenor" and "veulent etre de grands tenors" are
    # the same thing said. Nothing follows from it but what is said with the same words: never a kind of anything, so
    # it can make no answer that does not follow. Read by the tags of the forms model of the language; nothing when a
    # word is a word of logic or says not, when a word is no word of the language, or when it is long. What is said of
    # one is nothing either when it holds more than one thing said (a comma, a word that stands for one named
    # elsewhere: "un homme, c'est un homme"), or a number, which says how much or when ("depuis 2000")
    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $null }
    if ($Predicate -and ($Text.Trim() -replace '[.!?]+$', '') -match '[,;:]') { return $null }
    $plain = (($Text -replace "[,;:.!?]+", ' ') -replace '\s+', ' ').Trim()
    if (-not $plain) { return $null }
    $readings = @($model.ReadText($plain))
    if ($readings.Count -eq 0 -or $readings.Count -gt 8) { return $null }
    $logic = Get-LambekLogicWord -Language $Language
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $denying = @($general['Negations'] | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" })
    $words = [System.Collections.Generic.List[string]]::new()
    $content = $false
    for ($r = 0; $r -lt $readings.Count; $r++) {
        $reading = $readings[$r]
        $form = "$($reading.Form)"
        $low = $form.ToLowerInvariant()
        if ("$($reading.Upos)" -eq 'PUNCT') { continue }
        # (a word that says whose before a noun is no pronoun standing for one named elsewhere, whether its treebanks tag
        # it so or not: Dutch "mijn kat")
        $owning = "$($reading.Upos)" -eq 'PRON' -and "|$($reading.Feats)|" -match '\|Poss=Yes\|' -and $r + 1 -lt $readings.Count -and "$($readings[$r + 1].Upos)" -in 'NOUN', 'ADJ'
        if ($Predicate -and "$($reading.Upos)" -in 'PRON', 'NUM' -and -not $owning) { return $null }
        if (($logic -and $logic.Kinds.ContainsKey($low)) -or (ConvertTo-LambekNormalizedText -Text $low) -in $denying -or "|$($reading.Feats)|" -match '\|Polarity=Neg\|') { return $null }
        $known = $model.Knows($low) -or ($model.Lexicon -and $model.Lexicon.Forms.ContainsKey($low))
        # (a word the language does not know is taken only as a noun, an adjective or a name, as when reading by tags)
        if (-not $known -and -not ($form.Length -gt 0 -and [char]::IsUpper($form[0])) -and "$($reading.Upos)" -notin 'NOUN', 'ADJ', 'PROPN') { return $null }
        # (an article says nothing of what is said: "un", "de", "les", "the", "a")
        if ("$($reading.Upos)" -eq 'DET' -and "|$($reading.Feats)|" -match '\|PronType=Art\|') { continue }
        if ("$($reading.Upos)" -in 'NOUN', 'PROPN', 'ADJ', 'VERB', 'ADV', 'NUM') { $content = $true }
        $lemma = $(if ($reading.Lemma -and "$($reading.Upos)" -ne 'PROPN') { "$($reading.Lemma)" } else { $form })
        $words.Add((ConvertTo-LambekNormalizedText -Text $lemma))
    }
    if (-not $content -or $words.Count -eq 0) { return $null }
    return [pscustomobject]@{ Atoms = @("op:$($words -join ' ')") }
}
