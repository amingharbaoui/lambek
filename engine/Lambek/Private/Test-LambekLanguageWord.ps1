function Test-LambekLanguageWord {
    param([string] $Word)

    # "les", "old", "one" are file extensions somewhere, but first words of a sentence
    foreach ($language in Get-LambekAvailableLanguage) {
        $lexicon = Get-LambekLexicon -Language $language
        if ($lexicon.Signals.Contains($Word) -or $lexicon.Vocabulary.Contains($Word)) { return $true }
    }
    return $false
}
