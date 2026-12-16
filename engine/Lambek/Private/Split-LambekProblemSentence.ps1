function Split-LambekProblemSentence {
    param([string] $Text, [string] $Language)

    # The sentences of the message, each with what it was as written and whether it asks; ", et" and ", puis" start
    # another one. The rewrites of the language put each in its plainest form ("quel age a Marie" asks how many years)
    $problems = (Get-LambekLexicon -Language $Language).Dialogue['Problems']
    $and = (@($problems['And']) | ForEach-Object { [regex]::Escape($_) }) -join '|'
    $parts = [regex]::Split($Text.Trim(), "(?<=[.!?;])\s+|\s*,\s*(?=(?:$and)\s)")
    foreach ($part in $parts) {
        $original = $part.Trim()
        if (-not $original) { continue }
        $question = $original -match '\?\s*$'
        $plain = ($original -replace '[.!?;]+\s*$', '').Trim()
        $plain = [regex]::Replace($plain, "(?i)^(?:$and)\s+", '').Trim(' ', ',')
        foreach ($rule in @($problems['Rewrite'])) { $plain = [regex]::Replace($plain, $rule[0], $rule[1]) }
        $plain = ($plain -replace '\s+', ' ').Trim(' ', ',')
        if (-not $plain) { continue }
        [pscustomobject]@{ Text = $plain; Original = ($original -replace '[.;]+\s*$', '').Trim(); Question = $question }
    }
}
