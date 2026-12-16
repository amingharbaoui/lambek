function Get-LambekCategoryImplied {
    param([object[]] $Items, [string] $Language)

    # Someone said with "le", "ce" or whose it is ("le cerisier", "this shape", "ma soeur") is of the kind its words
    # name: a sentence "is", read from those words alone. Names and the user are not
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $general = (Get-LambekLexicon -Language $Language).Dialogue['General']
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($item in $Items) {
        $one = $item.Individual
        if (-not $one -or -not "$($one.Key)".StartsWith('the:') -or -not $seen.Add("$($one.Key)")) { continue }
        $tokens = @(Get-LambekCategoryToken -Text $one.Written)
        if ($tokens.Count -lt 2 -or ($tokens[0] -notin @($data['Definite']) -and $tokens[0] -notin @($general['Owners']))) { continue }
        $rest = @($tokens | Select-Object -Skip 1)
        if ($tokens[0] -in @($data['Definite']) -and $rest.Count -gt 1 -and $rest[0] -in @($general['Owners'])) { $rest = @($rest | Select-Object -Skip 1) }
        $term = ConvertTo-LambekCategoryTerm -Text ($rest -join ' ') -Language $Language -Bare
        if (-not $term -or @($term.Atoms).Count -eq 0) { continue }
        [pscustomobject]@{
            Kind = 'is'; Quantifier = ''; Subject = $null; Individual = $one; Predicate = $term; Verb = $false; Member = $false; Default = $false
            Written = [pscustomobject]@{ Subject = $one.Written; Predicate = ''; Object = '' }
        }
    }
}
