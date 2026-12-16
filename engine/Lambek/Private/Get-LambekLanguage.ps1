function Get-LambekLanguage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Tokens,

        # The text as it was typed, when there is one (its accents tell languages apart)
        [string] $Text,

        # A tie told apart by the words the forms of each language hold (for the readers of general rules; the router
        # was measured without it)
        [switch] $Forms,

        # With the forms and the text: how likely each language writes the words as typed (Get-LambekLanguageLikelihood),
        # for the readers of general rules and comparisons only (the language of a chat was measured without it)
        [switch] $Letters
    )

    # The frame language of the sentence: one clear winner, otherwise the language the chat is in, otherwise English
    $scores = Get-LambekLanguageScore -Tokens $Tokens -Text $Text -Forms:$Forms -Letters:$Letters
    $best = ($scores.Values | Measure-Object -Maximum).Maximum
    # (some evidence: with the forms, the languages do not all score the same, and within a point of the best is a tie,
    # less than a word of evidence, as the chat weighs it; without them, a word some language holds)
    $evidence = $(if ($Forms) { $best -gt ($scores.Values | Measure-Object -Minimum).Minimum } else { $best -gt 0 })
    $winners = @($scores.Keys | Where-Object { $scores[$_] -gt $best - 1 })
    # (a winner by no more than a small word over the language the chat is in wins only if the forms of its language,
    # learned from its treebanks, hold at least as many words of the sentence: "Cuantos gatos tenemos en total ?" in a
    # chat in Spanish is not French for "en" and "total")
    if ($evidence -and $winners.Count -eq 1 -and $script:LanguageHint -and $script:LanguageHint -ne $winners[0] -and $scores.Contains($script:LanguageHint) -and
        $scores[$script:LanguageHint] -ge $best - 2) {
        $written = @($(if ($Text) { "$Text" -split '[^\p{L}]+' } else { $Tokens }) | Where-Object { $_ } | ForEach-Object { $_.ToLowerInvariant() })
        $hinted = Get-LambekFormModel -Language $script:LanguageHint
        $won = Get-LambekFormModel -Language $winners[0]
        if ($hinted -and $won -and $written.Count -gt 0 -and
            @($written | Where-Object { $hinted.Knows($_) }).Count -gt @($written | Where-Object { $won.Knows($_) }).Count) { return $script:LanguageHint }
    }
    if ($evidence -and $winners.Count -eq 1) { return $winners[0] }
    # A tie with the language the chat is in: the chat's ("ma tante a 9 poules", in a chat in French, is not Italian
    # because "tante" is also an Italian word)
    # (without the app to say it, the chat is in the language of the last thing told in it)
    $chat = $script:LanguageHint
    if (-not $chat -and $script:Told -and $script:Told.Count -gt 0) {
        $last = $script:Told[$script:Told.Count - 1]
        if ($last.PSObject.Properties['Language']) { $chat = "$($last.Language)" }
    }
    if ($chat -and $chat -in $winners -and ($Forms -or $evidence)) { return $chat }
    # A tie: the language whose forms, learned from its treebanks, hold the most words of the sentence ("Rex es un
    # perro": "perro" is a word of Spanish, not of French)
    if ($Forms -and $evidence -and $winners.Count -gt 1) {
        # (as typed when the text is given, with its accents; else its words)
        $written = @($(if ($Text) { "$Text" -split '[^\p{L}]+' } else { $Tokens }) | Where-Object { $_ } | ForEach-Object { $_.ToLowerInvariant() })
        $held = @{}
        foreach ($winner in $winners) {
            $model = Get-LambekFormModel -Language $winner
            if (-not $model) { break }
            $held[$winner] = @($written | Where-Object { $model.Knows($_) }).Count
        }
        if ($written.Count -gt 0 -and $held.Count -eq $winners.Count) {
            $most = ($held.Values | Measure-Object -Maximum).Maximum
            $first = @($winners | Where-Object { $held[$_] -eq $most })
            if ($first.Count -eq 1) { return $first[0] }
        }
    }
    # A tie: the language of the first word only one of them has (the verb that opens a command carries its frame)
    if ($evidence) {
        foreach ($token in $Tokens) {
            $lower = $token.ToLowerInvariant()
            $in = @($winners | Where-Object { (Get-LambekLexicon -Language $_).Signals.Contains($lower) })
            if ($in.Count -eq 1) { return $in[0] }
        }
    }
    if ($script:LanguageHint -and (-not $evidence -or $script:LanguageHint -in $winners)) { return $script:LanguageHint }
    if ($evidence) {
        # A tie: English first, then French, then by name (a stable order)
        foreach ($first in 'en', 'fr') { if ($first -in $winners) { return $first } }
        return @($winners | Sort-Object)[0]
    }
    return 'en'
}
