function Get-LambekWordSense {
    param([string] $Token, [string] $Language)

    $lexicon = Get-LambekLexicon -Language $Language

    # A word of manner: the suffix of the language on a long word that takes no plural ("rapidement", "quickly")
    foreach ($suffix in $lexicon.MannerSuffixes) {
        if ($Token.Length -ge $suffix.Length + 4 -and $Token.EndsWith($suffix)) {
            [pscustomobject]@{ Sense = 'manner'; With = ' ' }
        }
    }

    # An extension of the packs that shortens the word: its letters in order, the first one first, found early,
    # with only vowels and at most one consonant left out ("temporaires": t-m-p is .tmp, "backup": b-a-k is .bak).
    # Only one extension may fit best
    $found = foreach ($extension in Get-LambekPackExtension) {
        $letters = $extension.Substring(1)
        if ($letters.Length -lt 3 -or $letters.Length -ge $Token.Length -or $letters[0] -ne $Token[0]) { continue }
        $at = 0
        $last = -1
        $skipped = 0
        foreach ($letter in $letters.ToCharArray()) {
            $next = $Token.IndexOf($letter, $at)
            if ($next -lt 0) { $last = -1; break }
            $skipped += @($Token.Substring($at, $next - $at).ToCharArray() | Where-Object { $_ -notmatch '[aeiouy]' }).Count
            $last = $next
            $at = $next + 1
        }
        if ($last -lt 0 -or $skipped -gt 1) { continue }
        $spread = ($last + 1) / $Token.Length
        if ($spread -le 0.6) { [pscustomobject]@{ Extension = $extension; Spread = $spread + $skipped } }
    }
    $ranked = @($found | Sort-Object Spread, Extension)
    if ($ranked.Count -eq 1 -or ($ranked.Count -gt 1 -and $ranked[0].Spread -lt $ranked[1].Spread)) {
        [pscustomobject]@{ Sense = 'abbreviation'; With = $ranked[0].Extension }
    }
}
