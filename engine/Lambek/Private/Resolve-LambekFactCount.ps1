function Resolve-LambekFactCount {
    # "combien de pays sont membres de l'Union europeenne ?", "how many countries are in the European Union?": counted
    # only among things Lambek has every one of (every country of the world), as Query.Counts says; never among those it
    # has only the best known of (the books of an author)
    param([string[]] $Words, [string] $Language, [hashtable] $Facts)

    $base = Get-LambekFactBase
    $query = $Facts['Query']
    if (-not $query.Contains('Counts')) { return $null }
    $fillers = [System.Collections.Generic.HashSet[string]]::new([string[]] @($Facts['Fillers']), [StringComparer]::Ordinal)
    # (the question word first, after small words only: "actuellement, combien de pays...")
    $first = 0
    while ($first -lt $Words.Count -and $fillers.Contains($Words[$first])) { $first++ }
    $howmany = @(Find-LambekFactSpan -Words $Words -Phrases @($Facts['Questions']['howmany']) -From $first -Before ($first + 1))
    if ($howmany.Count -eq 0) { return $null }
    $at = $first + $howmany[0].Length
    foreach ($entry in @($query['Counts'])) {
        $kind = "$($entry['Kind'])"
        $property = "$($entry['Property'])"
        $noun = @(Find-LambekFactSpan -Words $Words -Phrases @($Facts['Kinds'][$kind]) -From $at -Before ($at + 1))
        if ($noun.Count -eq 0) { continue }
        $marks = [bool[]]::new($Words.Count)
        for ($k = 0; $k -lt $at + $noun[0].Length; $k++) { $marks[$k] = $true }
        foreach ($cue in @(Find-LambekFactSpan -Words $Words -Phrases @($entry['Words']) -From ($at + $noun[0].Length))) {
            for ($k = $cue.Start; $k -lt $cue.Start + $cue.Length; $k++) { $marks[$k] = $true }
        }
        # The thing they belong to: a name no word read is part of, that things of that kind point at
        $found = $null
        foreach ($mention in @($base.Find(($Words -join ' ')) | Sort-Object { - $_.Length }, Start)) {
            $free = $true
            for ($k = $mention.Start; $k -lt $mention.Start + $mention.Length; $k++) { if ($marks[$k]) { $free = $false; break } }
            if (-not $free) { continue }
            $groups = @($mention.Things | Where-Object { $group = $_; @($base.Having($property, $group.Id) | Where-Object { $_.Is($kind) }).Count -gt 0 })
            if ($groups.Count -eq 0) { continue }
            if ($groups.Count -gt 1 -and $groups[0].Links -lt 2 * $groups[1].Links) { return $null }
            $found = [pscustomobject]@{ Mention = $mention; Thing = $groups[0] }
            for ($k = $mention.Start; $k -lt $mention.Start + $mention.Length; $k++) { $marks[$k] = $true }
            break
        }
        if (-not $found) { continue }
        $left = @(for ($k = 0; $k -lt $Words.Count; $k++) { if (-not $marks[$k] -and -not $fillers.Contains($Words[$k])) { $k } })
        if ($left.Count -gt 0) { continue }

        $members = @($base.Having($property, $found.Thing.Id) | Where-Object { $_.Is($kind) })
        $label = $found.Thing.Label($Language)
        $before = @($(if ($found.Mention.Start -gt 0) { $Words[([math]::Max(0, $found.Mention.Start - 2))..($found.Mention.Start - 1)] }))
        $place = Get-LambekFactPlace -Label $label -Language $Language -Facts $Facts -Before $before -Thing $found.Thing
        if (-not $place) { return $null }
        $sentence = "$($entry['Say'])" -replace '\{count\}', "$($members.Count)" -replace '\{of\}', $place.Of
        $core = "wikidata(count, $kind, $property, $($found.Thing.Id), $($members.Count))"
        $fact = Add-LambekFactRead -Text ($sentence + $Facts['According'] + '.') -Language $Language -Core $core -Thing $found.Thing.Id -Property $property -Bare "$sentence."
        return [pscustomobject]@{ Language = $Language; Reply = ($sentence + $Facts['According'] + '.'); Fact = $fact }
    }
    return $null
}
