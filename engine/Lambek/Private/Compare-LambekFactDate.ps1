function Compare-LambekFactDate {
    # Which of two dates comes first, as far as both are known (the year, the month, the day): -1, 1, or 0 when they
    # are the same as far as that; nothing for a date that is not a date
    param([object] $First, [object] $Second)

    $parts = foreach ($date in $First, $Second) {
        $match = [regex]::Match("$($date.Value)", '^(-?)(\d+)-(\d{2})-(\d{2})$')
        if (-not $match.Success) { return $null }
        $year = [int] $match.Groups[2].Value
        if ($match.Groups[1].Value) { $year = - $year }
        $precision = 9
        if ("$($date.Extra)" -match '^\d+$') { $precision = [int] $date.Extra }
        if ($precision -lt 9) { return $null }
        , @($year, [int] $match.Groups[3].Value, [int] $match.Groups[4].Value, $precision)
    }
    $precision = [math]::Min($parts[0][3], $parts[1][3])
    $count = $precision - 8
    for ($k = 0; $k -lt $count; $k++) {
        if ($parts[0][$k] -lt $parts[1][$k]) { return -1 }
        if ($parts[0][$k] -gt $parts[1][$k]) { return 1 }
    }
    return 0
}
