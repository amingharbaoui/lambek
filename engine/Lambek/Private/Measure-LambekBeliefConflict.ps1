function Measure-LambekBeliefConflict {
    param([object[]] $Rows, [string[]] $Names)

    # Dempster-Shafer: the grammar and the words as two experts; their masses on each action, the rest on ignorance.
    # The mass they put on different actions (K) is the conflict; the rule itself is never used (Zadeh's paradox)
    $grammar = $Names.IndexOf('Grammar')
    $words = @('Cosine', 'WordJaccard', 'NGramJaccard', 'Edit' | ForEach-Object { $Names.IndexOf($_) } | Where-Object { $_ -ge 0 })
    $first = @{}
    $second = @{}
    $sumFirst = 1.0
    $sumSecond = 1.0
    foreach ($row in $Rows) {
        $first[$row.Action] = [math]::Max(0, $row.Values[$grammar])
        $lexical = 0.0
        foreach ($k in $words) { $lexical += $row.Values[$k] / $words.Count }
        $second[$row.Action] = [math]::Max(0, $lexical)
        $sumFirst += $first[$row.Action]
        $sumSecond += $second[$row.Action]
    }
    $conflict = 0.0
    foreach ($a in $first.Keys) {
        foreach ($b in $second.Keys) {
            if ($a -ne $b) { $conflict += ($first[$a] / $sumFirst) * ($second[$b] / $sumSecond) }
        }
    }
    return $conflict
}
