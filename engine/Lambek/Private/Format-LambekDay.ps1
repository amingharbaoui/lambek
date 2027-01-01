function Format-LambekDay {
    # A day as Lambek writes it, as chosen in the settings: as this computer writes its dates (system), in the words of
    # the language ("1 janvier 2027", or the pattern given), or in figures, day first (dmy), month first (mdy) or year
    # first (iso)
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [datetime] $Day,

        [Parameter(Mandatory)]
        [string] $Language,

        # How it is written in words, in the culture given; else as any day of the world
        [string] $Pattern,

        [cultureinfo] $Culture = [cultureinfo]::GetCultureInfo($Language),

        # With the name of the day before the figures (the pattern in words says it by itself)
        [switch] $Weekday,

        # Nothing when the user reads days in words: the caller writes them its own way
        [switch] $OnlyFigures
    )

    $choice = Get-LambekDayFormat
    $figures = @{ dmy = 'dd/MM/yyyy'; mdy = 'MM/dd/yyyy'; iso = 'yyyy-MM-dd' }[$choice]
    if ($figures -or $choice -eq 'system') {
        $written = $(if ($figures) { $Day.ToString($figures, [cultureinfo]::InvariantCulture) } else { $Day.ToString('d', [cultureinfo]::CurrentCulture) })
        if ($Weekday) { return "$($Day.ToString('dddd', $Culture)) $written" }
        return $written
    }
    if ($OnlyFigures) { return $null }
    if ($Pattern) { return $Day.ToString($Pattern, $Culture) }
    return Format-LambekWorldDay -Value $Day.ToString('yyyy-MM-dd', [cultureinfo]::InvariantCulture) -Language $Language
}
