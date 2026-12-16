function Get-LambekGuardWord {
    # The negations, exceptions and doubts of every language file, read once
    if ($script:GuardWords) { return $script:GuardWords }
    $negations = [System.Collections.Generic.List[string]]::new()
    $exclusions = [System.Collections.Generic.List[string]]::new()
    $doubts = [System.Collections.Generic.List[string]]::new()
    foreach ($file in Get-ChildItem -Path (Join-Path $PSScriptRoot '../Data/Languages') -Filter '*.json' | Sort-Object Name) {
        $data = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
        foreach ($word in @($data['Negations'])) { if ($word -and -not $negations.Contains($word)) { $negations.Add($word) } }
        foreach ($word in @($data['Exclusions'])) { if ($word -and -not $exclusions.Contains($word)) { $exclusions.Add($word) } }
        foreach ($word in @($data['Doubts'])) { if ($word -and -not $doubts.Contains($word)) { $doubts.Add($word) } }
    }
    $script:GuardWords = [pscustomobject]@{ Negations = $negations.ToArray(); Exclusions = $exclusions.ToArray(); Doubts = $doubts.ToArray() }
    return $script:GuardWords
}
