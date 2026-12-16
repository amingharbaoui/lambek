function Resolve-LambekFact {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # "quelle est la capitale du Nigeria ?", "who wrote Hamlet?", "ou est ne Gandhi ?": one fact read in Wikidata.
    # Else a question made of several: "ou est ne l'auteur de Germinal ?", "Mozart est-il ne avant Beethoven ?",
    # "quelle est la ville la plus peuplee du Japon ?" (Resolve-LambekFactQuery)
    $base = Get-LambekFactBase
    if (-not $base) { return $null }
    $plain = [LambekFacts]::Plain($Text)
    $all = @($plain -split ' ' | Where-Object { $_ })
    if ($all.Count -eq 0 -or $all.Count -gt 24) { return $null }
    $asked = $Text.Trim().EndsWith('?')
    $first = Get-LambekLanguage -Tokens @(Get-LambekLanguageToken -Text $Text)
    $languages = @(@($first) + @(Get-LambekAvailableLanguage | Where-Object { $_ -ne $first }) | Where-Object { (Get-LambekLexicon -Language $_).Facts })
    # Only a question is looked up: a question mark, a word that asks ("qui", "how many"), or a way of asking that
    # opens it ("dis-moi", "tell me"). An order or a thing told is no question about the world, and is not looked up.
    # A way of asking asks as a question mark does: "dis-moi la capitale de la France" (Facts.Asking, among the
    # openers, after a greeting: "salut, dis-moi...")
    if (-not $asked) {
        $asking = $false
        foreach ($language in $languages) {
            $facts = (Get-LambekLexicon -Language $language).Facts
            $from = 0
            foreach ($pass in 1..2) {
                $open = @(Find-LambekFactSpan -Words $all -Phrases @($facts['Openers']) -From $from -Before ($from + 1))
                if ($open.Count -eq 0) { break }
                $said = $all[$from..($from + $open[0].Length - 1)] -join ' '
                if ($facts.Contains('Asking') -and $said -in @($facts['Asking'])) { $asked = $true }
                $from += $open[0].Length
            }
            if ($asked) { break }
            $questions = @($facts['Questions'].Values | ForEach-Object { @($_) } | Where-Object { $_ })
            if (@(Find-LambekFactSpan -Words $all -Phrases $questions).Count -gt 0) { $asking = $true; break }
        }
        if (-not $asked -and -not $asking) { return $null }
    }
    $read = Resolve-LambekFactReading -Plain $plain -Asked $asked -Languages $languages -Text $Text
    if ($read) { return $read }
    return Resolve-LambekFactQuery -Plain $plain -Asked $asked -Languages $languages
}
