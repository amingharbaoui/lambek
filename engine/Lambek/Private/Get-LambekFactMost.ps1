function Get-LambekFactMost {
    # The most (or least) of a kind in a place said after it ("du Japon", "d'Europe", "in Brazil"), or in the world
    # ("du monde", or nothing said): every thing of that kind in that place, by the value of one fact
    param([string[]] $Words, [int] $At, [hashtable] $Entry, [string] $Kind, [string] $Language, [hashtable] $Facts)

    $base = Get-LambekFactBase
    $query = $Facts['Query']
    $scope = $null
    $end = $At
    $linker = @()
    $world = @(Find-LambekFactSpan -Words $Words -Phrases @($query['World']) -From $At -Before ($At + 1))
    if ($world.Count -gt 0) { $end = $At + $world[0].Length }
    else {
        $in = @(Find-LambekFactSpan -Words $Words -Phrases @($query['In']) -From $At -Before ($At + 1))
        if ($in.Count -gt 0) {
            $j = $At + $in[0].Length
            $linker = @($Words[$At..($j - 1)])
            # (the place: a thing other facts of that kind point at, by the paths Query.Within gives: a country for a
            # city, a continent for a city or a country)
            $paths = @($query['Within'][$Kind])
            $mentions = @($base.Find(($Words -join ' ')) | Where-Object Start -EQ $j | Sort-Object Length -Descending)
            foreach ($mention in $mentions) {
                $places = @($mention.Things | Where-Object { $_.Labels.Count -gt 0 })
                $places = @($places | Where-Object { $place = $_; @($paths | Where-Object { $base.Having("$(@($_)[-1])".TrimEnd('!'), $place.Id).Count -gt 0 }).Count -gt 0 })
                if ($places.Count -eq 0) { break }
                if ($places.Count -gt 1 -and $places[0].Links -lt 2 * $places[1].Links) { return $null }
                $scope = $places[0]
                $end = $j + $mention.Length
                break
            }
            if (-not $scope) { return $null }
        }
    }

    # Every thing of the kind in that place, with the value of the fact
    $property = "$($Entry['Property'])"
    $template = "$($Entry['Say'][$Kind])"
    $counted = $template.Contains('{year}')
    $kept = [System.Collections.Generic.List[object]]::new()
    # (in the world: on the Earth, a mountain or a river in a country, Query.WorldNeeds: Olympus Mons is on Mars)
    $needs = $(if (-not $scope -and $query.Contains('WorldNeeds') -and $query['WorldNeeds'].Contains($Kind)) { "$($query['WorldNeeds'][$Kind])" })
    $within = [string[]] @(foreach ($path in @($query['Within'][$Kind])) { @($path) -join ' ' })
    foreach ($thing in $base.OfKind($Kind)) {
        if ($scope -and -not $base.Within($thing, $scope, $within)) { continue }
        if ($needs -and @($thing.Values($needs)).Count -eq 0) { continue }
        $values = @($thing.Values($property))
        if ($values.Count -eq 0) { continue }
        # (a count: one only, of a known year, a count without one is not kept; a measure: the largest of those given,
        # as for the radius of a planet at its equator and at its poles)
        if ($counted) {
            if ($values.Count -ne 1 -or "$($values[0].Extra)" -notmatch '^\d{4}$') { continue }
        }
        $numbers = @(foreach ($value in $values) {
                $number = 0.0
                if ([double]::TryParse($value.Value, [Globalization.NumberStyles]::Float, [cultureinfo]::InvariantCulture, [ref] $number)) { $number }
            })
        if ($numbers.Count -eq 0) { continue }
        $kept.Add([pscustomobject]@{ Thing = $thing; Number = ($numbers | Measure-Object -Maximum).Maximum; Year = $values[0].Extra })
    }
    if ($kept.Count -lt 2) { return $null }
    $sorted = @($kept | Sort-Object Number -Descending:($Entry['Order'] -eq 'max'))
    # Two equal at the top, and it is not known which
    if ($sorted[0].Number -eq $sorted[1].Number) { return $null }
    $best = $sorted[0]

    $digits = Format-LambekFactNumber -Number ([decimal] $best.Number) -Facts $Facts
    if ($scope) {
        # (with the small words the user said before it: "de France", "du Japon", "d'Afrique", "in Brazil")
        $label = $scope.Label($Language)
        $said = $linker -join ' '
        if ($said -eq 'd') { $where = "d'$label" }
        else { $where = "$said $label" }
    }
    else {
        $where = "$($query['WorldSay'])"
        if ($query.Contains('WorldSays') -and $query['WorldSays'].Contains($Kind)) { $where = "$($query['WorldSays'][$Kind])" }
    }
    if (-not $template -or ($counted -and -not $best.Year)) { return $null }
    # (with its article, for the kinds of Query.Named: "le Nigeria", "la Loire", "the Nile"; a city or a planet
    # without: "Paris", "Jupiter")
    $value = $best.Thing.Label($Language)
    if ($Kind -in @($query['Named'])) {
        if ($Facts.Contains('Places') -and $Facts['Places']) {
            $article = Get-LambekFactPlace -Label $value -Language $Language -Facts $Facts
            if ($article) { $value = $article.The }
        }
        elseif ($query.Contains('Articles') -and $query['Articles'].Contains($Kind)) { $value = "$($query['Articles'][$Kind]) $value" }
    }
    $fill = @{ scope = $where; value = $value; digits = $digits; year = $best.Year }
    $sentence = [regex]::Replace($template, '\{(\w+)\}', { param($m) "$($fill[$m.Groups[1].Value])" })
    $core = "wikidata($($Entry['Order']), $property, $Kind, $(if ($scope) { $scope.Id } else { 'world' }), $($best.Thing.Id))"
    $fact = Add-LambekFactRead -Text ($sentence + $Facts['According'] + '.') -Language $Language -Core $core -Thing $best.Thing.Id -Property $property -Bare "$sentence."
    return [pscustomobject]@{ Thing = $best.Thing; End = $end; Line = ($sentence + $Facts['According'] + '.'); Fact = $fact }
}
