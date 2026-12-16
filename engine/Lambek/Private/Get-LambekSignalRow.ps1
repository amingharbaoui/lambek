function Get-LambekSignalRow {
    param([pscustomobject] $Evidence)

    # For each action, the scores of its best example (best by the words, as the choice does)
    $scoring = Get-LambekScoring
    $fields = @{ Cosine = 'Cosine'; WordJaccard = 'WordJaccard'; NGramJaccard = 'NGramJaccard'; Edit = 'EditSimilarity' }
    foreach ($candidate in $Evidence.Candidates) {
        $best = $null
        $bestText = -1.0
        foreach ($example in $candidate.Examples) {
            $text = 0.0
            foreach ($name in $fields.Keys) { $text += $scoring.Weights[$name] * $example.($fields[$name]) }
            if ($text -gt $bestText) { $bestText = $text; $best = $example }
        }
        $structure = 0.5
        if ($candidate.PSObject.Properties['StructureScore']) { $structure = [double] $candidate.StructureScore }
        [pscustomobject]@{
            Action = $candidate.Action.Id
            Values = [double[]] @([double] $candidate.GrammarScore, $structure, [double] $best.Cosine, [double] $best.WordJaccard, [double] $best.NGramJaccard, [double] $best.EditSimilarity)
        }
    }
}
