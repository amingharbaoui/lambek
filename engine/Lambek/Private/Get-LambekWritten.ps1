function Get-LambekWritten {
    param([pscustomobject] $Request, [string[]] $Words)

    # The words as the user wrote them, with their accents and capitals
    $written = @{}
    foreach ($match in [regex]::Matches("$($Request.Original)", '[\p{L}\p{N}]+')) {
        $plain = ConvertTo-LambekNormalizedText -Text $match.Value
        if (-not $written.ContainsKey($plain)) { $written[$plain] = $match.Value }
    }
    # A number as it was written ("two brothers", not "_number_ brothers"): the words of number one after the other;
    # with several numbers in the sentence, the value read
    $numbers = @()
    $known = $null
    if ($Request.PSObject.Properties['Language'] -and $Request.Language) { $known = (Get-LambekLexicon -Language $Request.Language).Numbers }
    $span = @()
    foreach ($match in @([regex]::Matches("$($Request.Original)", '[\p{L}\p{N}]+')) + @($null)) {
        $plain = if ($match) { ConvertTo-LambekNormalizedText -Text $match.Value } else { '' }
        if ($plain -match '^\d+$' -or ($known -and $plain -and $known.Contains($plain))) { $span += $match.Value; continue }
        if ($span.Count -gt 0) { $numbers += ($span -join ' '); $span = @() }
    }
    $values = @($Request.Entities | Where-Object { $_.Type -eq 'number' } | ForEach-Object { "$($_.Raw)" })
    # (and any other thing read as one, as it was written: "_duration_" is "3 days", the first of its kind not said yet)
    $others = @{}
    $said = @(foreach ($word in $Words) {
            if ($word -eq '_number_') { if ($numbers.Count -eq 1) { $numbers[0] } elseif ($values.Count -gt 0) { $values[0] } else { $word } }
            elseif ($word -match '^_([a-z]+)_$' -and $Request.PSObject.Properties['Entities']) {
                $type = $Matches[1]
                $these = @($Request.Entities | Where-Object { "$($_.Type)" -eq $type -and $_.Raw })
                $at = $(if ($others.ContainsKey($type)) { $others[$type] } else { 0 })
                if ($at -lt $these.Count) { $others[$type] = $at + 1; "$($these[$at].Raw)" } else { $word }
            }
            elseif ($written.ContainsKey($word)) { $written[$word] }
            else { $word }
        })
    return ($said -join ' ')
}
