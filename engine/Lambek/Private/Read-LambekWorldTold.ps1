function Read-LambekWorldTold {
    # A sentence told, as one fact of the world: "Zorg wrote Blip" gives Blip, P50 (its author), Zorg. Nothing when the
    # words learned from the questions do not all have a type there, or when two readings do not say the same
    param([string] $Text, [string] $Language, [LambekWorld] $World)

    if (-not $Language -or $Text.TrimEnd() -match '[?\uFF1F]$') { return $null }
    $reader = Get-LambekQuestionReader -Language $Language
    if (-not $reader) { return $null }
    $forms = Get-LambekFormModel -Language $Language
    if (-not $forms) { return $null }
    # (one year at most, the only number: a day said in full is left to the readers of what is told)
    $year = $null
    $numbers = @([regex]::Matches($Text, '\d+') | ForEach-Object Value)
    if ($numbers.Count -gt 1 -or ($numbers.Count -eq 1 -and $numbers[0] -notmatch '^[12]\d{3}$')) { return $null }
    if ($numbers.Count -eq 1) { $year = $numbers[0] }
    $fact = $reader.Tell($World, $Text, $forms, $year, $year)
    if ($fact) { return , [string[]] $fact }
}
