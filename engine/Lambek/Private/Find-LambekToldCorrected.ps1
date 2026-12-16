function Find-LambekToldCorrected {
    param([pscustomobject] $Fact, [object[]] $Facts)

    # What a thing told in the place of what was told takes back: the last thing told before with the same verb, of the
    # same one, with the same kinds of complements ("habite a Lyon" for "habite a Paris"), saying something else
    if (-not "$($Fact.Action)".StartsWith('verb:') -or -not $Fact.PSObject.Properties['Parameters'] -or -not $Fact.Parameters) { return $null }
    $keys = (@($Fact.Parameters.Keys | ForEach-Object { "$_" } | Sort-Object) -join '|')
    if (-not $keys) { return $null }
    $older = @($Facts | Where-Object {
            $_ -and -not [object]::ReferenceEquals($_, $Fact) -and -not ($_.PSObject.Properties['Replaced'] -and $_.Replaced) -and
            "$($_.Action)" -eq "$($Fact.Action)" -and "$($_.Agent)" -eq "$($Fact.Agent)" -and "$($_.Name)" -eq "$($Fact.Name)" -and
            $_.PSObject.Properties['Parameters'] -and $_.Parameters -and (@($_.Parameters.Keys | ForEach-Object { "$_" } | Sort-Object) -join '|') -eq $keys -and
            "$($_.Core)" -cne "$($Fact.Core)"
        })
    if ($older.Count -eq 0) { return $null }
    return $older[-1]
}
