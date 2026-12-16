function Split-LambekCategoryCorrection {
    param([string] $Text, [string] $Language)

    # What a correction tells, as sentences of their own: "Tom est un chien, pas un chat" is "Tom est un chien" and
    # "Tom n'est pas un chat"; "Tom n'est pas un chat mais un chien" is "Tom n'est pas un chat" and "Tom est un chien".
    # The first part that reads says who it is about; a part that does not read is what is said of the same one, denied
    # when it holds a word that denies. Nothing when no part reads, or a part is anything else
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $lead = @($data['Lead'] | Where-Object { $_ } | ForEach-Object { [regex]::Escape("$_") })
    $denying = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($word in @($general['Negations'])) { if ($word) { [void] $denying.Add("$word") } }
    $joins = '\s*,\s*'
    if ($lead.Count -gt 0) { $joins += "|\s+(?:$($lead -join '|'))\s+" }
    $pieces = @([regex]::Split($Text, "(?i)$joins") | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($pieces.Count -eq 0 -or @($pieces | Where-Object { $_ -notmatch "^[\p{L}'\u2019 -]+$" }).Count -gt 0) { return @() }
    $first = Read-LambekCategorySentence -Sentence $pieces[0] -Language $Language
    if (-not $first -or $first.Kind -notin 'is', 'isnot' -or -not $first.Individual) { return @() }
    $said = [System.Collections.Generic.List[string]]::new()
    $said.Add($pieces[0])
    $sentences = $data['Sentences']
    foreach ($piece in @($pieces | Select-Object -Skip 1)) {
        $words = @($piece -split "\s+|(?<=['\u2019])")
        $denied = @($words | Where-Object { $denying.Contains(("$_" -replace "['\u2019]$", '')) }).Count -gt 0
        $what = (@($words | Where-Object { -not $denying.Contains(("$_" -replace "['\u2019]$", '')) }) -join ' ').Trim()
        $shape = $(if ($denied) { 'isnot' } else { 'is' })
        if (-not $what -or -not $sentences[$shape]) { return @() }
        $sentence = $sentences[$shape] -f $first.Individual.Written, $what
        $read = Read-LambekCategorySentence -Sentence $sentence -Language $Language
        if (-not $read -or $read.Kind -ne $shape) { return @() }
        $said.Add($sentence)
    }
    return $said.ToArray()
}
