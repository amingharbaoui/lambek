function Get-LambekFactAge {
    # The age of a person in whole years: at death, or today for a person with no death read. Nothing when a date is
    # not known to the day, is given twice, is before year 1, or when the person would be older than 120 today
    param([LambekThing] $Thing)

    $births = @($Thing.Values('P569'))
    $deaths = @($Thing.Values('P570'))
    if ($births.Count -ne 1 -or $deaths.Count -gt 1) { return $null }
    $dates = @($births) + @($deaths)
    if (@($dates | Where-Object { $_.Extra -ne '11' -or $_.Value -notmatch '^\d{4}-\d{2}-\d{2}$' }).Count -gt 0) { return $null }
    $born = [datetime]::ParseExact($births[0].Value, 'yyyy-MM-dd', [cultureinfo]::InvariantCulture)
    $dead = $deaths.Count -eq 1
    $end = $(if ($dead) { [datetime]::ParseExact($deaths[0].Value, 'yyyy-MM-dd', [cultureinfo]::InvariantCulture) } else { (Get-LambekNow).Date })
    $years = $end.Year - $born.Year
    if ($end.Month -lt $born.Month -or ($end.Month -eq $born.Month -and $end.Day -lt $born.Day)) { $years-- }
    if ($years -lt 0 -or (-not $dead -and $years -gt 120)) { return $null }
    return [pscustomobject]@{ Years = $years; Dead = $dead }
}
