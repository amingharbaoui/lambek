function Format-LambekWorldDay {
    # A day of the world ("1986-02-11", "1986-02", "1986", "-43-03-15") as the language writes it, without a word of a
    # sentence around it. The year 0 is 1 BC: -43 is 44 BC
    param([Parameter(Mandatory)] [string] $Value, [Parameter(Mandatory)] [string] $Language)

    if ($Value -notmatch '^(?<y>-?\d+)(-(?<m>\d\d))?(-(?<d>\d\d))?$') { return $null }
    $year = [long] $Matches['y']
    $month = [int] "0$($Matches['m'])"
    $day = [int] "0$($Matches['d'])"
    $said = "$year"
    $facts = (Get-LambekLexicon -Language $Language).Facts
    $dates = $(if ($facts) { $facts['Dates'] })
    if ($year -le 0) {
        # (a language with no words for it says no year before our era)
        if (-not $dates) { return $null }
        $said = $dates['BeforeEra'] -f (1 - $year)
    }
    # Between the Gregorian calendar and the last countries of the West to take it, one day has two dates: the calendar
    # is said (Format-LambekFactDate), or the year alone
    $two = $day -and $year -gt 0 -and $year -lt 1753 -and "$($year.ToString('0000'))-$($month.ToString('00'))-$($day.ToString('00'))" -ge '1582-10-15'
    if ($two -and -not ($dates -and $dates['Gregorian'])) { return $said }
    if ($month -lt 1) { return $said }
    $culture = [cultureinfo]::GetCultureInfo($Language)
    $pattern = $(if ($day -lt 1) { $culture.DateTimeFormat.YearMonthPattern } else { ($culture.DateTimeFormat.LongDatePattern -replace "dddd,?\s*(de )?", '' -replace '\s*,\s*$', '').Trim() })
    # (the year put in afterwards: a date of .NET has none before our era)
    $date = [datetime]::new(2000, $month, [math]::Max(1, $day))
    if ($day -eq 1 -and $dates -and $dates['First']) { $pattern = $pattern -replace '\bd\b', "'$($dates['First'])'" }
    $written = $date.ToString(($pattern -replace 'y+', "'%'"), $culture).Replace('%', $said)
    if ($two) { $written = $dates['Gregorian'] -f $written }
    return $written
}
