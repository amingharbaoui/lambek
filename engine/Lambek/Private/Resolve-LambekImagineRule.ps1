function Resolve-LambekImagineRule {
    param([string] $Supposed, [string] $Language)

    # "et s'il pleuvait ?" with rules told with "si": what the rules would give from it, and what it would set aside
    $data = (Get-LambekCategoryVocabulary -Language $Language).Data
    $imagine = $data['Imagine']
    try { $request = ConvertTo-LambekRequest -Text $Supposed -Language $Language } catch { return $null }
    $reading = Get-LambekGeneralReading -Request $request
    if (-not $reading -or $reading.Kind -ne 'statement') { return $null }
    $fact = ConvertTo-LambekGeneralFact -Reading $reading -Request $request
    $held = @(Get-LambekWhyHeld)
    $rules = @($held | Where-Object { $_.PSObject.Properties['Condition'] -and $_.Condition })
    if ($rules.Count -eq 0) { return $null }
    $facts = @($held | Where-Object { -not ($_.PSObject.Properties['Condition'] -and $_.Condition) })
    $opposite = [pscustomobject]@{ Core = "$($fact.Core)"; Negated = -not [bool] $fact.Negated }
    $aside = @($facts | Where-Object { Test-LambekHold -Fact $_ -Condition $opposite })
    $world = @($rules) + @($facts | Where-Object { $aside -notcontains $_ }) + @($fact)
    $before = @(Get-LambekDeduced -Facts $held | Where-Object { $_.PSObject.Properties['Deduced'] -and $_.Deduced } | ForEach-Object { [LambekBoard]::Canonical("$($_.Core)") })
    $after = @(Get-LambekDeduced -Facts $world | Where-Object { $_.PSObject.Properties['Deduced'] -and $_.Deduced })
    $new = @($after | Where-Object { [LambekBoard]::Canonical("$($_.Core)") -notin $before -and (Get-LambekProofLeaf -Fact $_) -contains $fact })
    # (the board keeps only what follows from what was told)
    [void] (Get-LambekDeduced -Facts $held)
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add(($imagine['Header'] -f $Supposed))
    if ($aside.Count -gt 0) {
        $lines.Add($imagine['SetAside'])
        foreach ($other in $aside) { $lines.Add("- $(Format-LambekFact -Fact $other -Language $Language -Register 'vous' -Bare)") }
    }
    if ($new.Count -gt 0) {
        $lines.Add($imagine['Follows'])
        foreach ($consequence in $new) { $lines.Add("- $(Format-LambekFact -Fact $consequence -Language $Language -Register 'vous' -Bare)") }
    }
    else { $lines.Add($imagine['Nothing']) }
    $lines.Add($imagine['Kept'])
    Set-LambekLastProof
    return ($lines -join "`n")
}
