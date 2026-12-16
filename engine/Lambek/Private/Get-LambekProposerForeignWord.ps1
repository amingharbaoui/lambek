function Get-LambekProposerForeignWord {
    param([System.Collections.Generic.List[object]] $Seeds)

    # For each action, the words its sentences use in all the languages: one of them is sometimes mixed in
    $words = @{}
    foreach ($seed in $Seeds) {
        if ($seed.Label -eq 'none') { continue }
        if (-not $words.ContainsKey($seed.Label)) { $words[$seed.Label] = [System.Collections.Generic.List[string]]::new() }
        foreach ($word in $seed.Words) {
            if ($word -notlike '<*' -and -not $words[$seed.Label].Contains($word)) { $words[$seed.Label].Add($word) }
        }
    }
    $result = @{}
    foreach ($label in $words.Keys) { $result[$label] = [string[]] $words[$label].ToArray() }
    return $result
}
