function Get-LambekImagineQuestion {
    param([string] $Asked, [pscustomobject] $Item, [string] $Language)

    # "est-ce qu'il volerait", "volerait-il", "would he fly": the question about the one imagined, read as a question
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $pronouns = @($data['Imagine']['Pronouns'])
    $question = $Asked.Trim()
    if ($Item.Individual -and $pronouns.Count -gt 0) {
        $name = $Item.Individual.Written
        $alt = ($pronouns | ForEach-Object { [regex]::Escape("$_") }) -join '|'
        $inverted = [regex]::Match($question, "(?i)^(\S+?)-(?:t-)?(?:$alt)(?![\p{L}])(.*)$")
        if ($inverted.Success) { $question = "$($data['Imagine']['AskPrefix'])$name $($inverted.Groups[1].Value)$($inverted.Groups[2].Value)" }
        $question = [regex]::Replace($question, "(?i)(?<![\p{L}])qu['\u2019](?:$alt)(?![\p{L}])", "que $name")
        $question = [regex]::Replace($question, "(?i)(?<![\p{L}])(?:$alt)(?![\p{L}])", $name)
    }
    $question = (($question -replace ',', ' ') -replace '\s+', ' ').Trim()
    $read = Read-LambekCategorySentence -Sentence $question -Language $Language -Question -Imagined
    if (-not $read -or $read.Kind -notin 'askis', 'askdoes') { return $null }
    return $read
}
