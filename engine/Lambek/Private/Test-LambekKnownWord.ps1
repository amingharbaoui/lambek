function Test-LambekKnownWord {
    # Whether a word in small letters is one Lambek or a language knows: a small word or a word of its packs or of talk,
    # a frequent word of the language, a form of its dictionaries; in any of the languages given
    param([string] $Word, [string[]] $Languages)

    $plain = ConvertTo-LambekNormalizedText -Text $Word
    foreach ($other in $Languages) {
        $known = Get-LambekLexicon -Language $other
        if ($known.StopWords.Contains($plain) -or $known.Vocabulary.Contains($plain) -or $known.BaseForms.ContainsKey($plain) -or $known.TalkWords.Contains($plain)) { return $true }
        if ($known.Negations -contains $plain -or $known.Exclusions -contains $plain) { return $true }
        if ($known.Shorthand -and $known.Shorthand.Contains($plain)) { return $true }
        $heardOften = Get-LambekFluency -Language $other
        if ($heardOften -and $heardOften.Knows($Word)) { return $true }
        $words = Get-LambekDictionary -Language $other
        if ($words -and @($words.Lemmas($Word, $other)).Count -gt 0) { return $true }
        $forms = Get-LambekFormModel -Language $other
        if ($forms -and $forms.Lexicon -and $forms.Lexicon.Forms.ContainsKey($Word.ToLowerInvariant())) { return $true }
        # (a form its treebanks have: "quienes", never "quieres")
        if ($forms -and $forms.Tags.ContainsKey($Word.ToLowerInvariant())) { return $true }
        # (a word written without its accents is the word: "escribia" is "escribia" with its accent, never a slip)
        if ($forms -and (Get-LambekPlainForm -Language $other -Forms $forms).Contains($plain)) { return $true }
        if ((Get-LambekDialogueWord -Language $other).Contains($plain)) { return $true }
    }
    return $false
}
