function Get-LambekCategoryEmbeddingWord {
    param([string] $Language)

    # The words that put one sentence inside another, learned for each language (Dialogue.General): the verbs that say
    # what someone believes ("croire", "glauben") or knows ("savoir", "wissen"), as lemmas, and the verb that asks to
    # forget ("oublier", "vergessen"), as its lemma and the forms said to ask it ("vergiss"); the word that opens what is
    # believed ("que", "dass"); the words of a condition ("si", "wenn"); and those that may open what follows it ("alors")
    if ($null -eq $script:CategoryEmbeddingWords) { $script:CategoryEmbeddingWords = @{} }
    if ($script:CategoryEmbeddingWords.ContainsKey($Language)) { return $script:CategoryEmbeddingWords[$Language] }
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $set = {
        param($words)
        $out = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($word in @($words)) { if ($word) { [void] $out.Add((ConvertTo-LambekNormalizedText -Text "$word").TrimEnd("'")) } }
        , $out
    }
    $attitudes = $(if ($general -and $general['Attitudes']) { $general['Attitudes'] } else { @{} })
    $words = [pscustomobject]@{
        Believing  = & $set $attitudes['Believing']
        Knowing    = & $set $attitudes['Knowing']
        Forgetting = & $set $attitudes['Forgetting']
        That       = & $set $attitudes['That']
        Conditions = & $set $(if ($general) { $general['Conditions'] })
        Then       = & $set $(if ($general) { $general['Then'] })
    }
    $script:CategoryEmbeddingWords[$Language] = $words
    return $words
}
