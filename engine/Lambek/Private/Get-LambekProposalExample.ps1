function Get-LambekProposalExample {
    param([string] $Action, [string] $Language, [string] $Text)

    # The example sentences of the action in the language asked, else in English, else in any language
    $examples = @()
    $found = $Language
    foreach ($pack in $script:Packs.Values) {
        foreach ($candidate in $pack.Actions) {
            if ($candidate.Id -ne $Action -or -not $candidate.Contains('Examples')) { continue }
            foreach ($try in @($Language, 'en') + @($candidate.Examples.Keys | Sort-Object)) {
                if ($try -and $candidate.Examples.Contains($try) -and @($candidate.Examples[$try]).Count -gt 0) {
                    $examples = @($candidate.Examples[$try])
                    $found = $try
                    break
                }
            }
        }
    }
    if ($examples.Count -eq 0) { return [pscustomobject]@{ Text = $null; Language = $Language } }

    # The one closest to the request: words shared / words of either (Jaccard); the first one of a tie
    $words = @([LambekTransformerText]::Words($Text) | Select-Object -Unique)
    $best = $examples[0]
    $bestScore = -1.0
    foreach ($example in $examples) {
        $own = @([LambekTransformerText]::Words($example) | Select-Object -Unique)
        $shared = @($own | Where-Object { $_ -in $words }).Count
        $score = $shared / ($words.Count + $own.Count - $shared)
        if ($score -gt $bestScore) {
            $best = $example
            $bestScore = $score
        }
    }
    [pscustomobject]@{ Text = [string] $best; Language = $found }
}
