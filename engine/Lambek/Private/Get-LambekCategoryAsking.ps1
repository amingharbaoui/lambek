function Get-LambekCategoryAsking {
    param([string] $Text, [string] $Language)

    # "I do not know", in the language, for a single sentence its reader of rules reads as a question of whether one is
    # or does something (askis, askdoes...); nothing for any other
    if (-not $Language -or -not (Get-LambekCategoryVocabulary -Language $Language)) { return $null }
    $sentences = @(Split-LambekCategorySentence -Text $Text -Language $Language)
    if ($sentences.Count -ne 1 -or -not $sentences[0].Question) { return $null }
    $read = Read-LambekCategorySentence -Sentence $sentences[0].Text -Language $Language -Question
    if (-not $read -or "$($read.Kind)" -notlike 'ask*') { return $null }
    $say = (Get-LambekLexicon -Language $Language).Dialogue.Say
    if (-not $say -or -not $say['NotKnown']) { return $null }
    return "$($say['NotKnown'])"
}
