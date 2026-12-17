function Format-LambekDefinition {
    param([pscustomobject] $Definition)

    # One line per sense: part of speech, definition, synonyms; WordNet defines in English, a dictionary of the
    # language itself in that language
    $answer = (Get-LambekLexicon -Language $Definition.Language).Answer.Define
    if (@($Definition.Senses).Count -eq 0) { return $answer.Unknown -f $Definition.Word }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(($answer.Head -f $Definition.Senses[0].Lemma))
    $number = 1
    foreach ($sense in $Definition.Senses) {
        $line = "$number. ($($answer.Pos[$sense.Pos])) $($sense.Definition)"
        if (@($sense.Synonyms).Count -gt 0) { $line += ' ' + ($answer.Synonyms -f (@($sense.Synonyms | Select-Object -First 4) -join ', ')) }
        $lines.Add($line)
        $number++
    }
    # (definitions written in the language of the question say their own source; WordNet's are in English)
    if ($Definition.PSObject.Properties['Source'] -and $Definition.Source) { $lines.Add(($answer.SourceOwn -f $Definition.Source)) }
    else { $lines.Add(($answer.Source -f $(if ($Definition.Of -eq 'fr') { 'WOLF, WordNet' } else { 'WordNet' }))) }
    return $lines -join "`n"
}
