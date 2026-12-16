function Get-LambekCorrectedPhrase {
    param([string] $Text, [string[]] $Words, [string] $With)

    if ($Words.Count -eq 1) { return Get-LambekCorrectedText -Text $Text -Word $Words[0] -With $With }

    # The words one after the other, with only spaces between them, never inside quotes
    $quotes = @([regex]::Matches($Text, '"[^"]*"|\u00AB[^\u00BB]*\u00BB|\u201C[^\u201D]*\u201D'))
    $found = @([regex]::Matches($Text, '(?<![\p{L}\p{M}\p{N}_\\/:.%$~@-])[\p{L}\p{M}]+(?![\p{L}\p{M}\p{N}_\\/:@-]|\.\w)'))
    for ($i = 0; $i -le $found.Count - $Words.Count; $i++) {
        $same = $true
        for ($k = 0; $k -lt $Words.Count; $k++) {
            $match = $found[$i + $k]
            if ((ConvertTo-LambekNormalizedText -Text $match.Value) -ne $Words[$k]) { $same = $false; break }
            if ($k -gt 0) {
                $before = $found[$i + $k - 1]
                if ($Text.Substring($before.Index + $before.Length, $match.Index - $before.Index - $before.Length) -notmatch '^\s+$') { $same = $false; break }
            }
        }
        if (-not $same) { continue }
        $start = $found[$i].Index
        $inside = @($quotes | Where-Object { $start -ge $_.Index -and $start -lt $_.Index + $_.Length }).Count -gt 0
        if ($inside) { continue }
        $last = $found[$i + $Words.Count - 1]
        return $Text.Substring(0, $start) + $With + $Text.Substring($last.Index + $last.Length)
    }
    return $Text
}
