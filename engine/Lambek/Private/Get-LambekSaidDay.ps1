function Get-LambekSaidDay {
    param([pscustomobject] $Request)

    # The day, week, month or year the words of time point at, counted from today:
    # "yesterday" told on Tuesday and "yesterday" asked on Friday are not the same day
    $dialogue = (Get-LambekLexicon -Language $Request.Language).Dialogue
    if (-not $dialogue -or -not $dialogue['Times']) { return $null }
    $text = " $(@($Request.Tokens) -join ' ') "
    foreach ($phrase in @($dialogue['Times'].Keys) | Sort-Object { -$_.Length }, { $_ }) {
        if (-not $text.Contains(" $phrase ")) { continue }
        $unit, $offset = "$($dialogue['Times'][$phrase])" -split ':'
        $today = (Get-LambekNow).Date
        $invariant = [cultureinfo]::InvariantCulture
        switch ($unit) {
            'day' { return $today.AddDays([int] $offset).ToString('yyyy-MM-dd', $invariant) }
            'week' {
                $day = $today.AddDays(7 * [int] $offset)
                return '{0:0000}-W{1:00}' -f [System.Globalization.ISOWeek]::GetYear($day), [System.Globalization.ISOWeek]::GetWeekOfYear($day)
            }
            'month' { return $today.AddMonths([int] $offset).ToString('yyyy-MM', $invariant) }
            'year' { return $today.AddYears([int] $offset).ToString('yyyy', $invariant) }
        }
        return $null
    }
    return $null
}
