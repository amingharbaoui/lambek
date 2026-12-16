function Format-LambekFactDate {
    # 1802-02-26 said as far as its precision goes: the day (11), the month (10), the year (9); less precise, nothing
    param([string] $Value, [string] $Precision, [hashtable] $Facts)

    if ($Value -notmatch '^(-?\d+)-(\d\d)-(\d\d)$') { return $null }
    $year = [long] $Matches[1]
    $month = [int] $Matches[2]
    $day = [int] $Matches[3]
    $dates = $Facts['Dates']
    $yearSaid = "$year"
    if ($year -le 0) { $yearSaid = $dates['BeforeEra'] -f [math]::Abs($year) }
    switch ([int] "0$Precision") {
        11 {
            if ($month -lt 1 -or $day -lt 1) { return $null }
            $name = $Facts['Months'][$month - 1]
            $number = "$day"
            if ($day -eq 1 -and $dates['First']) { $number = $dates['First'] }
            # (English says the month first: "on February 26, 1802")
            if ($dates['Day'] -like 'on *') { return $dates['Day'] -f "$name $day, $yearSaid" }
            return $dates['Day'] -f "$number $name $yearSaid"
        }
        10 {
            if ($month -lt 1) { return $null }
            return $dates['Month'] -f "$($Facts['Months'][$month - 1]) $yearSaid"
        }
        9 { return $dates['Year'] -f $yearSaid }
    }
    return $null
}
