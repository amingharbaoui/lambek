function Get-LambekNounLemmaSet {
    # A noun and the lemmas it is a form of, normalized: as the dictionary has it, and as the treebanks and the forms of
    # the language read it where the dictionary does not ("konijnen" is "konijn", "honden" is "hond"). One thing for all
    # its forms: "1 konijn" and "3 konijnen" are counted together
    param([string] $Word, [string] $Language, $Dictionary, $Model)
    $plain = ConvertTo-LambekNormalizedText -Text $Word
    $set = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    [void] $set.Add($plain)
    if ($Dictionary) { foreach ($lemma in @($Dictionary.Lemmas($plain, $Language) | Where-Object { $_.Pos -eq 'n' })) { [void] $set.Add((ConvertTo-LambekNormalizedText -Text "$($lemma.Lemma)")) } }
    if ($Model) {
        $form = $Word.ToLowerInvariant()
        $tags = $null
        if ($Model.Tags.TryGetValue($form, [ref] $tags)) {
            foreach ($tag in @($tags | Where-Object { "$_" -like 'NOUN|*' })) { $lemma = $Model.LemmaFor($form, $tag); if ($lemma) { [void] $set.Add((ConvertTo-LambekNormalizedText -Text "$lemma")) } }
        }
        $entries = $null
        if ($Model.Lexicon -and $Model.Lexicon.TryGet($form, [ref] $entries)) {
            foreach ($entry in @($entries | Where-Object { "$($_.Upos)" -eq 'NOUN' -and $_.Lemma })) { [void] $set.Add((ConvertTo-LambekNormalizedText -Text "$($entry.Lemma)")) }
        }
    }
    return , $set
}
