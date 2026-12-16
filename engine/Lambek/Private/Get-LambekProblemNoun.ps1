function Get-LambekProblemNoun {
    param([string] $Noun, [string] $Language)

    # The thing counted, the same whatever its number: "chats" and "chat" are one thing
    $plain = ConvertTo-LambekNormalizedText -Text $Noun
    $dictionary = Get-LambekDictionary -Language $Language
    if ($dictionary) {
        $lemma = @($dictionary.Lemmas($plain, $Language) | Where-Object { $_.Pos -eq 'n' } | Select-Object -First 1)
        if ($lemma.Count -gt 0) { return ConvertTo-LambekNormalizedText -Text "$($lemma[0].Lemma)" }
    }
    return $plain
}
