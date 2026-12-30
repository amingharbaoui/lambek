function Get-LambekQuestionLanguage {
    # The languages a sentence about the world may be in, the one it was read in first: "Zorg a ecrit Blip" has two
    # names and two short words, and passes for English. Another language is tried only when its questions say every word
    # the sentence writes without a capital
    param([Parameter(Mandatory)] [string] $Text, [string] $Language)

    $words = @([regex]::Matches($Text, '[^\W_]+') | ForEach-Object Value | Where-Object { [char]::IsLower($_[0]) } | ForEach-Object { [LambekFacts]::Plain($_) } | Where-Object { $_ } | Select-Object -Unique)
    if ($Language) { $Language }
    if ($words.Count -eq 0) { return }
    foreach ($other in Get-LambekAvailableLanguage) {
        if ($other -eq $Language) { continue }
        $reader = Get-LambekQuestionReader -Language $other
        if ($reader -and @($words | Where-Object { -not $reader.Common.ContainsKey($_) }).Count -eq 0) { $other }
    }
}
