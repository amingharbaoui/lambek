function Get-LambekFactReply {
    # The sentence of one reading: the thing named, the values of its fact, said with the words of the language
    param([pscustomobject] $Candidate, [LambekFacts] $Base, [hashtable] $Facts, [string] $Language, [string[]] $Words)

    $relation = $Candidate.Relation
    $property = "$($relation['Property'])"
    $mention = $Candidate.Mention
    # The thing: the best known of those the name names, when it is far better known than the next one; a person
    # named by the last word of their name only when that is clear beyond doubt
    $things = @($Candidate.Things)
    # A first name said alone ("Tom") names one person only when that one is far better known than all others given
    # it ("Napoleon"); else it is asked which one is meant, never guessed
    $given = [bool] ($mention.PSObject.Properties['Given'] -and $mention.Given)
    $ratio = $(if ($mention.Surname) { 3 } else { 2 })
    if ($given -and ($property -eq 'Description' -or $things[0].Links -lt 50 -or ($things.Count -gt 1 -and $things[0].Links -lt $ratio * $things[1].Links))) {
        if (-not $Facts['Which']) { return $null }
        $name = "$($mention.Name)"
        return [pscustomobject]@{ Reply = ($Facts['Which'] -f $name); Which = $true; Candidate = $Candidate }
    }
    if ($mention.Surname -and ($property -eq 'Description' -or $things[0].Links -lt 50)) { return $null }
    if ($things.Count -gt 1 -and $things[0].Links -lt $ratio * $things[1].Links) { return $null }
    $thing = $things[0]
    $label = $thing.Label($Language)
    $female = @($thing.Values('P21') | Where-Object { $_.Value -in 'Q6581072', 'Q1052281' }).Count -gt 0
    $template = "$($relation['Say'])"
    if ($Candidate.Object) { $template = "$($relation['SayYes'])" }
    $fill = @{ label = $label; e = $(if ($female) { 'e' } else { '' }) }
    $core = $null

    if ($property -eq 'Description') {
        $description = $thing.Description($Language)
        if (-not $description) { return $null }
        $fill.description = $description
        $core = "wikidata($($thing.Id), description)"
    }
    elseif ($property -eq 'Age') {
        # "a quel age est mort Mozart ?", "how old is Barack Obama?": the years between birth and death, or until today;
        # only from dates known to the day, one of each (a person with no death read is taken as living)
        $age = Get-LambekFactAge -Thing $thing
        if ($null -eq $age) { return $null }
        if (-not $age.Dead) { $template = "$($relation['SayAlive'])" }
        $fill.age = $age.Years
        $core = "wikidata($($thing.Id), age, $($age.Years))"
    }
    elseif ($Candidate.Inverse) {
        # "Paris est la capitale de quel pays ?", "qu'a ecrit Victor Hugo ?": the things whose fact points at this one
        $subjects = @($Base.Having($property, $thing.Id) | Where-Object { $_.Labels.Count -gt 0 } | Select-Object -First 3)
        if ($subjects.Count -eq 0) { return $null }
        $names = @($subjects | ForEach-Object { $_.Label($Language) })
        $fill.value = Join-LambekFactList -Items $names -And $Facts['And']
        if ($template.Contains('{valueof}')) {
            if ($subjects.Count -ne 1) { return $null }
            $place = Get-LambekFactPlace -Label $names[0] -Language $Language -Facts $Facts -Thing $subjects[0]
            if (-not $place) { $template = "$($relation['Bare'])" } else { $fill.valueof = $place.Of }
        }
        $core = "wikidata($($thing.Id), $property, inverse)"
    }
    else {
        $values = @($thing.Values($property))
        if ($values.Count -eq 0) { return $null }
        $shape = $values[0].Value
        if ($shape -match '^Q\d+$') {
            $named = @($values | ForEach-Object { $Base.Thing($_.Value) } | Where-Object { $_ -and $_.Labels.Count -gt 0 })
            if ($named.Count -eq 0) { return $null }
            # Yes or no: is the thing asked about one of the values?
            if ($Candidate.Object) {
                $asked = @($Candidate.Object.Things | Where-Object { $_.Id -in @($named | ForEach-Object Id) })
                $yes = $asked.Count -gt 0
                if (-not $yes) { $template = "$($relation['SayNo'])" }
                if (-not $template) { return $null }
                $fill.object = $(if ($yes) { $asked[0].Label($Language) } else { @($Candidate.Object.Things)[0].Label($Language) })
                # (with the small words said before it: "membre de l'Union europeenne", "a member of the European Union")
                $said = @()
                if ($Candidate.PSObject.Properties['ObjectStart'] -and $Candidate.ObjectStart -gt 0) { $said = @($Words[([math]::Max(0, $Candidate.ObjectStart - 2))..($Candidate.ObjectStart - 1)]) }
                $objectPlace = Get-LambekFactPlace -Label $fill.object -Language $Language -Facts $Facts -Before $said
                $fill.objectof = $(if ($objectPlace) { $objectPlace.Of } else { $fill.object })
            }
            # (many values: the best known of them, Limit: the actors of a film, what a country is a member of)
            if ($relation.Contains('Limit') -and $named.Count -gt [int] $relation['Limit']) { $named = @($named | Sort-Object { - $_.Links }, Id | Select-Object -First ([int] $relation['Limit'])) }
            $labels = @($named | ForEach-Object { $_.Label($Language) })
            $fill.value = Join-LambekFactList -Items $labels -And $Facts['And']
            $fill.bare = $fill.value
            if ($named.Count -gt 1 -and $relation.Contains('Plural')) { $template = "$($relation['Plural'])" }
            # With their articles, in French ("le yen", "la livre sterling"), where the sentence needs them
            if ($template -match '\{(the|valuein|valueof)\}') {
                $places = @($named | ForEach-Object { Get-LambekFactPlace -Label $_.Label($Language) -Language $Language -Facts $Facts -Thing $_ })
                if (@($places | Where-Object { -not $_ }).Count -gt 0 -or $places.Count -eq 0) {
                    if (-not $relation.Contains('Bare')) { return $null }
                    $template = "$($relation['Bare'])"
                }
                else {
                    $fill.the = Join-LambekFactList -Items @($places | ForEach-Object The) -And $Facts['And']
                    $fill.valuein = Join-LambekFactList -Items @($places | ForEach-Object In) -And $Facts['And']
                    $fill.valueof = Join-LambekFactList -Items @($places | ForEach-Object Of) -And $Facts['And']
                }
            }
            $core = "wikidata($($thing.Id), $property, $(@($named | ForEach-Object Id) -join ' '))"
        }
        elseif ($relation.Contains('Unit')) {
            # A measure (an area, a length, a height): the largest of those given, as Wikidata gives several (the radius
            # of a planet at its equator and at its poles)
            $numbers = @($values | ForEach-Object { [decimal] $_.Value } | Sort-Object -Descending)
            $fill.measure = Format-LambekFactNumber -Number $numbers[0] -Facts $Facts
            $core = "wikidata($($thing.Id), $property, $($numbers[0]))"
        }
        elseif ($property -eq 'P1082') {
            $number = [decimal] $values[0].Value
            $digits = $number.ToString('#,0', [cultureinfo]::InvariantCulture) -replace ',', $Facts['Number']['Group']
            $fill.number = $(if ($values[0].Extra) { $Facts['Number']['Of'] -f $digits, $values[0].Extra } else { $Facts['Number']['OfUndated'] -f $digits })
            $core = "wikidata($($thing.Id), $property, $($values[0].Value))"
        }
        else {
            # A date: two dates given for the same thing, and it is not known which one is right
            if ($values.Count -gt 1) { return $null }
            $date = Format-LambekFactDate -Value $values[0].Value -Precision $values[0].Extra -Facts $Facts
            if (-not $date) { return $null }
            $fill.date = $date
            $core = "wikidata($($thing.Id), $property, $($values[0].Value))"
        }
    }

    # The thing named, as a French sentence needs it, from the words said before it ("du Nigeria")
    if ($template -match '\{(of|in|subject)\}') {
        $before = @()
        if ($Candidate.Start -gt 0) { $before = @($Words[([math]::Max(0, $Candidate.Start - 2))..($Candidate.Start - 1)]) }
        # (a name read with its article is said with it: "the capital of the United States")
        $first = "$(@("$($Candidate.Mention.Name)" -split ' ')[0])"
        $articles = $(if ($Facts.Contains('Places')) { $Facts['Places']['Before'] } else { @{ the = 'the' } })
        if ("$($Candidate.Mention.Name)".Contains(' ') -and $articles.Contains($first)) { $before = @($before) + @($first) }
        $place = Get-LambekFactPlace -Label $label -Language $Language -Facts $Facts -Before $before -Thing $thing
        if (-not $place) {
            # (in a yes or no, the bare sentence of that answer: BareYes, BareNo)
            $bare = 'Bare'
            if ($Candidate.Object) { $bare = $(if ($template -ceq "$($relation['SayNo'])") { 'BareNo' } else { 'BareYes' }) }
            if (-not $relation.Contains($bare)) { return $null }
            $template = "$($relation[$bare])"
        }
        else { $fill.of = $place.Of; $fill.in = $place.In; $fill.subject = $place.The }
    }
    if (-not $template) { return $null }
    $sentence = [regex]::Replace($template, '\{(\w+)\}', { param($m) $name = $m.Groups[1].Value; if ($fill.ContainsKey($name)) { "$($fill[$name])" } else { $m.Value } })
    if ($sentence -match '\{\w+\}') { return $null }
    $sentence = $sentence.Substring(0, 1).ToUpperInvariant() + $sentence.Substring(1)
    return [pscustomobject]@{ Reply = $sentence + $Facts['According'] + '.'; Bare = "$sentence."; Thing = $thing; Core = $core; Candidate = $Candidate }
}
