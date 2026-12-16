function Get-LambekCorrectedText {
    param([string] $Text, [string] $Word, [string] $With)

    # Only a word standing alone: never inside quotes, a path, a file name or an address
    $from = $Word
    $to = $With
    $quotes = @([regex]::Matches($Text, '"[^"]*"|\u00AB[^\u00BB]*\u00BB|\u201C[^\u201D]*\u201D'))
    return [regex]::Replace($Text, '(?<![\p{L}\p{M}\p{N}_\\/:.%$~@-])[\p{L}\p{M}]+(?![\p{L}\p{M}\p{N}_\\/:@-]|\.\w)', {
            param($match)
            foreach ($quote in $quotes) {
                if ($match.Index -ge $quote.Index -and $match.Index -lt $quote.Index + $quote.Length) { return $match.Value }
            }
            if ((ConvertTo-LambekNormalizedText -Text $match.Value) -ne $from) { return $match.Value }
            return $to
        })
}
