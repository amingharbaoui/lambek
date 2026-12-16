function Get-LambekRanking {
    param(
        [pscustomobject] $Evidence,
        [System.Collections.IDictionary] $Weights,
        [string[]] $Without
    )

    # Weights without the left-out scorers, scaled back to a sum of 1
    $kept = @{}
    $total = 0.0
    foreach ($name in $Weights.Keys) {
        if ($name -in $Without) { continue }
        $kept[$name] = [double] $Weights[$name]
        $total += $kept[$name]
    }
    if ($total -le 0) { return @() }
    foreach ($name in @($kept.Keys)) { $kept[$name] = $kept[$name] / $total }

    $fields = @{ Cosine = 'Cosine'; WordJaccard = 'WordJaccard'; NGramJaccard = 'NGramJaccard'; Edit = 'EditSimilarity' }
    $scored = foreach ($candidate in $Evidence.Candidates) {
        $bestText = 0.0
        foreach ($example in $candidate.Examples) {
            $text = 0.0
            foreach ($name in $fields.Keys) {
                if ($kept.ContainsKey($name)) { $text += $kept[$name] * $example.($fields[$name]) }
            }
            if ($text -gt $bestText) { $bestText = $text }
        }
        $score = $bestText
        if ($kept.ContainsKey('Grammar')) { $score += $kept['Grammar'] * $candidate.GrammarScore }
        [pscustomobject]@{ Id = $candidate.Action.Id; Score = $score }
    }
    return @($scored | Sort-Object @{ Expression = 'Score'; Descending = $true }, @{ Expression = 'Id' })
}
