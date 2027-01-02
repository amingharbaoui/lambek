function Resolve-LambekCalculation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Text
    )

    # A question Lambek answers by calculating, never by acting: arithmetic and equations (exact, in fractions),
    # a conversion between units, days between dates or the day of a date. Nothing else is taken for one
    $plain = ConvertTo-LambekNormalizedText -Text $Text
    $words = @($plain -split '[^\p{L}]+' | Where-Object { $_ })

    # The language whose words start the question ("combien font", "solve"), else the language of the words
    $language = $null
    $spaced = " $($plain -replace '\s+', ' ') "
    $opening = @(foreach ($candidate in Get-LambekAvailableLanguage) {
            $calculate = (Get-LambekLexicon -Language $candidate).Calculate
            if ($calculate -and @($calculate.Phrases | Where-Object { $spaced.StartsWith(" $_ ") }).Count -gt 0) { $candidate }
        })
    if ($opening.Count -gt 0) {
        $language = $opening[0]
        # ("calcule" opens a question in three languages: the one of the whole sentence is meant)
        if ($opening.Count -gt 1) {
            $whole = Get-LambekLanguage -Tokens $words
            if ($whole -in $opening) { $language = $whole }
            elseif ($script:LanguageHint -in $opening) { $language = $script:LanguageHint }
        }
    }
    if (-not $language) {
        $language = 'en'
        # (the letter x is a word of no language; an expression with no word is answered in the language of the chat)
        if (@($words | Where-Object { $_ -ne 'x' }).Count -gt 0) { $language = Get-LambekLanguage -Tokens $words }
        elseif ($script:LanguageHint) { $language = $script:LanguageHint }
    }
    $calculate = (Get-LambekLexicon -Language $language).Calculate
    if (-not $calculate) { return $null }

    # "quelle heure est-il ?", "what day is it?": the clock of this computer, in the language whose words ask it
    $clock = Resolve-LambekClock -Text $plain -Language $language
    if ($clock) { return $clock }

    foreach ($try in 'Dates', 'Convert', 'Function', 'Expression') {
        $found = switch ($try) {
            'Dates' { Resolve-LambekDateQuestion -Text $plain -Calculate $calculate -Language $language }
            'Convert' { Resolve-LambekConversion -Text $plain -Calculate $calculate -Language $language }
            'Function' {
                # A named operation ("derivee de", "gcd of"): the language of the sentence first, then the others
                foreach ($tongue in @($language) + @(Get-LambekAvailableLanguage | Where-Object { $_ -ne $language })) {
                    $other = (Get-LambekLexicon -Language $tongue).Calculate
                    if (-not $other -or -not $other.ContainsKey('Functions')) { continue }
                    $said = Resolve-LambekMathFunction -Plain $plain -Calculate $other -Language $tongue
                    if ($said) { $language = $tongue; $said; break }
                }
            }
            'Expression' { Resolve-LambekExpression -Text $Text -Plain $plain -Calculate $calculate -Language $language }
        }
        if ($found) { return [pscustomobject]@{ Language = $language; Answer = (@($found) -join "`n") } }
    }
    return $null
}
