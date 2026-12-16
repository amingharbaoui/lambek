function Get-LambekMemoryWeight {
    param([string] $Time, [datetime] $Now)

    # Old habits fade: an entry counts half after 30 days, a quarter after 60
    $age = ($Now - [datetime]::Parse($Time, [cultureinfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)).TotalDays
    return [math]::Pow(0.5, [math]::Max($age, 0) / 30)
}
