function Get-LambekDateInText {
    param([string] $Text, [hashtable] $Months, [datetime] $Today)

    # "12 mars 2026", "march 12", "2026-03-12", "12/03/2026" (day first), "1er janvier"
    $names = ($Months.Keys | Sort-Object Length -Descending | ForEach-Object { [regex]::Escape($_) }) -join '|'
    $pattern = "(?<iso>\b\d{4}-\d{2}-\d{2}\b)|(?<dmy>\b\d{1,2}/\d{1,2}/\d{4}\b)|\b(?<d>\d{1,2})(?:er|st|nd|rd|th)?\s+(?:of\s+)?(?<m>$names)(?:\s+(?<y>\d{4}))?\b|\b(?<m2>$names)\s+(?<d2>\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(?<y2>\d{4}))?\b"
    foreach ($match in [regex]::Matches($Text, $pattern)) {
        try {
            if ($match.Groups['iso'].Success) { [datetime]::ParseExact($match.Value, 'yyyy-MM-dd', [cultureinfo]::InvariantCulture); continue }
            if ($match.Groups['dmy'].Success) { [datetime]::ParseExact($match.Value, 'd/M/yyyy', [cultureinfo]::InvariantCulture); continue }
            $day = if ($match.Groups['d'].Success) { [int] $match.Groups['d'].Value } else { [int] $match.Groups['d2'].Value }
            $month = if ($match.Groups['m'].Success) { $Months[$match.Groups['m'].Value] } else { $Months[$match.Groups['m2'].Value] }
            $year = $Today.Year
            if ($match.Groups['y'].Success) { $year = [int] $match.Groups['y'].Value }
            elseif ($match.Groups['y2'].Success) { $year = [int] $match.Groups['y2'].Value }
            [datetime]::new($year, $month, $day)
        }
        catch { Write-Verbose "Not a date: $($match.Value)" }
    }
}
