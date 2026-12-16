function Read-LambekComparisonDenied {
    param([string] $Sentence, [string] $Language, [switch] $Told)

    # One told not more than another, read as what is so: "Max n'est pas plus grand que Tom" is "Tom est au moins aussi
    # grand que Max"; "Max n'est pas aussi grand que Tom", "Tom est plus grand que Max". Read with the words of the
    # sentence that say not taken out (each word the forms model reads with Polarity=Neg, or the word learned for "not";
    # "n'", "pas"), as one compared with another; then the two turned, and as much turned into more and more into as
    # much. Said back as it was said (Said). Nothing for a time ("pas avant"), or when it does not read
    $model = Get-LambekFormModel -Language $Language
    if (-not $model) { return $null }
    $not = @(Get-LambekNotWord -Language $Language)
    $readings = @($model.ReadText($Sentence))
    $kept = [System.Collections.Generic.List[string]]::new()
    $saidNot = [System.Collections.Generic.List[string]]::new()
    $denied = 0
    $glued = $false
    foreach ($reading in $readings) {
        $form = "$($reading.Form)"
        if ("|$($reading.Feats)|" -match '\|(Polarity|PronType)=Neg\|' -or (ConvertTo-LambekNormalizedText -Text $form) -in $not) { $denied++; $saidNot.Add($form); continue }
        # (a word cut off before the next one, "qu'", is written joined to it)
        if ($glued -and $kept.Count -gt 0) { $kept[$kept.Count - 1] += $form }
        else { $kept.Add($form) }
        $glued = $form -match "['\u2019]$"
    }
    if ($denied -lt 1 -or $denied -gt 2) { return $null }
    $said = ($Sentence.Trim() -replace '\p{P}+$', '').Trim()
    $items = @(Read-LambekComparison -Sentence ($kept -join ' ') -Language $Language -Denied -Told:$Told | Where-Object { $_ })
    if ($items.Count -eq 0 -or @($items | Where-Object { $_.Kind -ne 'compare' -or "$($_.Of)".StartsWith('time:') }).Count -gt 0) { return $null }
    # (told with its verb first, after the words that take back, "ist Max nicht groesser als Tom": said as a sentence
    # alone says it, the words that say not after the verb, "Max ist nicht groesser als Tom")
    $first = @($kept)[0]
    $alone = @("$($items[0].Said)" -split '\s+')
    $verbAt = [Array]::IndexOf($alone, $first)
    if ($Told -and $verbAt -gt 0 -and $saidNot.Count -eq 1) { $said = (@($alone[0..$verbAt]) + @($saidNot) + @($alone | Select-Object -Skip ($verbAt + 1))) -join ' ' }
    foreach ($item in $items) {
        $equal = [bool] ($item.PSObject.Properties['Equal'] -and $item.Equal)
        [pscustomobject]@{
            Kind    = 'compare'
            Of      = $item.Of
            Greater = $item.Smaller
            Smaller = $item.Greater
            Said    = $said
            Back    = $said
            Several = $item.Several
            Equal   = -not $equal
            Denied  = $true
        }
    }
}
