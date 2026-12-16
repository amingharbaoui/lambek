function Add-LambekFallenLine {
    param([System.Collections.Generic.List[string]] $Lines, [object[]] $Fallen, [System.Collections.IDictionary] $Data)

    # What had been concluded and no longer holds, said after what was taken back: "Ce que j'en avais conclu ne tient
    # plus : - Rex aboie." A language that learned no sentence for it says it does not know them now ("No se."), only
    # of those that what is told now does not say the contrary of
    $header = $Data['Fallen']
    $said = @($Fallen | Where-Object { -not ($_.PSObject.Properties['Same'] -and $_.Same) })
    if (-not $header) {
        $unknown = "$($Data['Unknown'])"
        if (-not $unknown -or $unknown -match '\{0\}') { return }
        $header = $unknown
        $said = @($said | Where-Object { -not $_.Opposite })
    }
    if ($said.Count -eq 0) { return }
    $Lines.Add($header)
    foreach ($one in $said) { $Lines.Add("- $($one.Sentence.Substring(0, 1).ToUpperInvariant())$($one.Sentence.Substring(1)).") }
}
