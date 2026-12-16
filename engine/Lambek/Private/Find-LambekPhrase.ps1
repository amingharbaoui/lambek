function Find-LambekPhrase {
    param([string[]] $Tokens, [object[]] $Phrases, [int] $From = 0)

    # Where one of the phrases starts among the words, and how many words it has; the longest first
    foreach ($phrase in @($Phrases | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" } | Sort-Object { -($_ -split ' ').Count })) {
        $words = @($phrase -split '\s+' | Where-Object { $_ })
        for ($i = $From; $i -le $Tokens.Count - $words.Count; $i++) {
            if (($Tokens[$i..($i + $words.Count - 1)] -join ' ') -eq ($words -join ' ')) { return [pscustomobject]@{ At = $i; Length = $words.Count } }
        }
    }
    return $null
}
