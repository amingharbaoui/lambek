function ConvertTo-LambekDigit {
    param([string] $Text)

    # The number words of every language, longest first ("dix-sept" before "dix")
    if (-not $script:NumberWords) {
        $words = @{}
        foreach ($language in Get-LambekAvailableLanguage) {
            $numbers = (Get-LambekLexicon -Language $language).Numbers
            if ($numbers) { foreach ($name in $numbers.Keys) { $words[$name] = [string] $numbers[$name] } }
        }
        $pattern = (@($words.Keys | Sort-Object @{ Expression = { $_.Length }; Descending = $true }, { $_ } | ForEach-Object { [regex]::Escape($_) }) -join '|')
        $script:NumberWords = [pscustomobject]@{ Values = $words; Pattern = "(?i)(?<![\p{L}\p{N}_\\/.-])($pattern)(?![\p{L}\p{N}_\\/.-])" }
    }
    if ($script:NumberWords.Values.Count -eq 0) { return $Text }
    return [regex]::Replace($Text, $script:NumberWords.Pattern, { param($match) $script:NumberWords.Values[$match.Value.ToLowerInvariant()] })
}
