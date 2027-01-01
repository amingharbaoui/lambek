function Resolve-LambekClock {
    param([string] $Text, [string] $Language)

    # "quelle heure est-il ?", "quel jour sommes-nous ?", "what year is it?": the clock of this computer, said as such.
    # Asked about another place ("quelle heure est-il a Tokyo"), Lambek says it only knows the time here
    $asked = (($Text -replace '[^\p{L}\p{N}]+', ' ') -replace '\s+', ' ').Trim()
    $now = Get-LambekNow
    foreach ($tongue in @($Language) + @(Get-LambekAvailableLanguage | Where-Object { $_ -ne $Language })) {
        $lexicon = Get-LambekLexicon -Language $tongue
        $calculate = $lexicon.Calculate
        $answer = $lexicon.Answer.Math
        if (-not $calculate -or -not $calculate.ContainsKey('Now') -or -not $answer['NowTime']) { continue }
        $culture = [cultureinfo]::GetCultureInfo($lexicon.Answer.Files.Culture)
        $said = $null
        $time = [regex]::Match($asked, $calculate.Now['Time'])
        if ($time.Success) {
            $said = $answer[$(if ($time.Groups['place'].Success) { 'NowElsewhere' } else { 'NowTime' })] -f $now.ToString($answer['TimeFormat'], $culture)
        }
        elseif ([regex]::IsMatch($asked, $calculate.Now['Today'])) { $said = $answer['NowToday'] -f (Format-LambekDay -Day $now -Language $tongue -Pattern $answer['TodayFormat'] -Culture $culture -Weekday) }
        elseif ([regex]::IsMatch($asked, $calculate.Now['Year'])) { $said = $answer['NowYear'] -f $now.Year }
        if ($said) { return [pscustomobject]@{ Language = $tongue; Answer = $said } }
    }
    return $null
}
