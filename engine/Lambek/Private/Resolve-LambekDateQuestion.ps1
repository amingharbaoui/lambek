function Resolve-LambekDateQuestion {
    param([string] $Text, [hashtable] $Calculate, [string] $Language)

    # "combien de jours entre le 12 mars et le 3 octobre", "quel jour de la semaine etait le 1 janvier 2000",
    # "quelle date dans 45 jours"; a date without a year is in the current year
    $answer = (Get-LambekLexicon -Language $Language).Answer.Math
    $culture = [cultureinfo]::GetCultureInfo((Get-LambekLexicon -Language $Language).Answer.Files.Culture)
    $format = $answer.DateFormat
    # (the day of the session: tests and benches set it)
    $today = (Get-LambekNow).Date

    # ("le treize decembre": the numbers of a date may be written in words)
    $dates = @(Get-LambekDateInText -Text ([LambekNumberWords]::Digitize($Text, $Language)) -Months $Calculate.Months -Today $today)

    if ([regex]::IsMatch($Text, $Calculate.Between) -and $dates.Count -ge 2) {
        $days = [LambekMath]::DaysBetween($dates[0], $dates[1])
        return Format-LambekPlural -Template $answer.Days -Language $Language -Values @([math]::Abs($days), $dates[0].ToString($format, $culture), $dates[1].ToString($format, $culture))
    }
    if ([regex]::IsMatch($Text, $Calculate.Weekday) -and $dates.Count -ge 1) {
        return $answer.Weekday -f $dates[0].ToString($format, $culture), $dates[0].ToString('dddd', $culture)
    }
    $later = [regex]::Match($Text, $Calculate.InDays)
    if ($later.Success) {
        $when = $today.AddDays([int] $later.Groups['n'].Value)
        return $answer.Later -f $later.Groups['n'].Value, $when.ToString("dddd $format", $culture)
    }
    return $null
}
