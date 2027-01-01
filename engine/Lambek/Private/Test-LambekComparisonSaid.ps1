function Test-LambekComparisonSaid {
    # Whether a text may compare one with another in a language, or say when a thing was done: it holds a word for
    # "than", "as", "before", "after" or a day counted from today, or a word that hides one ("del" is "di il"). Without
    # one, Read-LambekComparison reads nothing, and the sentence need not be cut and read in that language
    param([string] $Text, [string] $Language)

    if ($null -eq $script:ComparisonOpeners) { $script:ComparisonOpeners = @{} }
    if (-not $script:ComparisonOpeners.ContainsKey($Language)) {
        $words = Get-LambekComparisonWord -Language $Language
        $time = Get-LambekTimeWord -Language $Language
        $runs = @(if ($words) { @($words.Than) + @($words.Like) }) + @(if ($time) { @($time.Before) + @($time.After) + @($time.Days | ForEach-Object { $_.Words }) })
        $openers = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($run in $runs) { [void] $openers.Add(@("$run" -split '[^\p{L}\p{N}]+' | Where-Object { $_ })[0]) }
        $written = Get-LambekWrittenWord -Language $Language
        if ($written) { foreach ($piece in $written.Counts.Hiding($openers)) { [void] $openers.Add($piece) } }
        $script:ComparisonOpeners[$Language] = $openers
    }
    $openers = $script:ComparisonOpeners[$Language]
    foreach ($piece in (ConvertTo-LambekNormalizedText -Text $Text) -split '[^\p{L}\p{N}]+') { if ($openers.Contains($piece)) { return $true } }
    return $false
}
