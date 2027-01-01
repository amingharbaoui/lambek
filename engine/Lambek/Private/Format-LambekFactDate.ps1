function Format-LambekFactDate {
    # 1802-02-26 said as far as its precision goes: the day (11), the month (10), the year (9); less precise, nothing
    param([string] $Value, [string] $Precision, [hashtable] $Facts)

    if ($Value -notmatch '^(-?\d+)-(\d\d)-(\d\d)$') { return $null }
    $year = [long] $Matches[1]
    $month = [int] $Matches[2]
    $day = [int] $Matches[3]
    $dates = $Facts['Dates']
    # (the year 0 is 1 BC: Caesar died in the year -43, in 44 BC)
    $yearSaid = "$year"
    if ($year -le 0) { $yearSaid = $dates['BeforeEra'] -f (1 - $year) }
    switch ([int] "0$Precision") {
        11 {
            if ($month -lt 1 -or $day -lt 1) { return $null }
            $name = $Facts['Months'][$month - 1]
            $number = "$day"
            if ($day -eq 1 -and $dates['First']) { $number = $dates['First'] }
            # (English says the month first: "on February 26, 1802")
            $said = $(if ($dates['Day'] -like 'on *') { "$name $day, $yearSaid" } else { "$number $name $yearSaid" })
            # (in figures when the user chose so in the settings; a year before our era has none)
            $figures = $(if ($year -gt 0) { Format-LambekDay -Day ([datetime]::new($year, $month, $day)) -Language 'en' -OnlyFigures })
            if ($figures) { $said = $figures }
            # Until the last countries of the West took the Gregorian calendar, one day had two dates: Shakespeare died on
            # 23 April 1616 in England, 3 May on the calendar Wikidata counts by. Which one it is, is said
            if ($dates['Gregorian'] -and $year -lt 1753 -and "$($year.ToString('0000'))-$($month.ToString('00'))-$($day.ToString('00'))" -ge '1582-10-15') { $said = $dates['Gregorian'] -f $said }
            return $dates['Day'] -f $said
        }
        10 {
            if ($month -lt 1) { return $null }
            return $dates['Month'] -f "$($Facts['Months'][$month - 1]) $yearSaid"
        }
        9 { return $dates['Year'] -f $yearSaid }
    }
    return $null
}
