function Get-LambekWhyStatement {
    param([string] $Rest, [string] $Language)

    # What "pourquoi ..." asks about, as the sentence that says it: "Minou est-il noir" is "Minou est noir",
    # "suis-je mortel" is "je suis mortel"; "is the road wet" is "the road is wet", tried at every cut
    $words = (Get-LambekLexicon -Language $Language).Dialogue['Abduction']
    $said = [System.Collections.Generic.List[string]]::new()
    $inverted = @($words['Inverted'])
    if ($inverted.Count -gt 0) {
        $alt = ($inverted | ForEach-Object { [regex]::Escape("$_") }) -join '|'
        $straight = [regex]::Replace($Rest, "(?i)(\S+?)(?:-t)?-(?:$alt)(?![\p{L}])", '$1')
        $me = [regex]::Match($straight, '(?i)^(\S+?)-je(?![\p{L}])\s*(.*)$')
        if ($me.Success) { $straight = "je $($me.Groups[1].Value) $($me.Groups[2].Value)".Trim() }
        $said.Add($straight)
    }
    else { $said.Add($Rest) }
    $tokens = @($Rest -split ' ')
    $first = $tokens[0].ToLowerInvariant()
    if ($tokens.Count -ge 3 -and ($first -in @($words['Auxiliaries']) -or $first -in @($words['Do']))) {
        for ($cut = 2; $cut -lt $tokens.Count; $cut++) {
            $who = ($tokens[1..($cut - 1)] -join ' ')
            $what = ($tokens[$cut..($tokens.Count - 1)] -join ' ')
            if ($first -in @($words['Auxiliaries'])) { $said.Add("$who $($tokens[0]) $what") } else { $said.Add("$who $($tokens[0]) $what"); $said.Add("$who $what") }
        }
    }
    return @($said | Select-Object -Unique)
}
