function Get-LambekGuardWord {
    # The negations, exceptions and doubts of every language (learned: Get-LambekLogicWord), read once
    if ($script:GuardWords) { return $script:GuardWords }
    $negations = [System.Collections.Generic.List[string]]::new()
    $exclusions = [System.Collections.Generic.List[string]]::new()
    $doubts = [System.Collections.Generic.List[string]]::new()
    foreach ($file in Get-ChildItem -Path (Join-Path $PSScriptRoot '../Data/Languages') -Filter '*.json' | Sort-Object Name) {
        $logic = Get-LambekLogicWord -Language $file.BaseName
        foreach ($word in @($logic.Denials)) { if ($word -and -not $negations.Contains($word)) { $negations.Add($word) } }
        foreach ($word in @($logic.Exceptions)) { if ($word -and -not $exclusions.Contains($word)) { $exclusions.Add($word) } }
        foreach ($word in @($logic.Doubts)) { if ($word -and -not $doubts.Contains($word)) { $doubts.Add($word) } }
    }
    $script:GuardWords = [pscustomobject]@{ Negations = $negations.ToArray(); Exclusions = $exclusions.ToArray(); Doubts = $doubts.ToArray() }
    return $script:GuardWords
}
