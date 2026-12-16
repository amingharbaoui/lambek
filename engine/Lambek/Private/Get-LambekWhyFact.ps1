function Get-LambekWhyFact {
    param([pscustomobject] $Fact)

    # A thing told as it is read by the grammar: a general rule told is read again as a sentence about something
    if ("$($Fact.Action)" -ne 'verb:category' -or -not $Fact.Text) { return $Fact }
    $sentence = ("$($Fact.Text)".Trim() -replace '[.!;]+\s*$', '')
    try { $request = ConvertTo-LambekRequest -Text $sentence -Language "$($Fact.Language)" } catch { return $Fact }
    $reading = Get-LambekGeneralReading -Request $request
    if (-not $reading -or $reading.Kind -ne 'statement') { return $Fact }
    return (ConvertTo-LambekGeneralFact -Reading $reading -Request $request)
}
