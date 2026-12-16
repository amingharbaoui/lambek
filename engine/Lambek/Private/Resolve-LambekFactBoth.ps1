function Resolve-LambekFactBoth {
    # The things every condition holds for, each condition a fact read: "which actor starred in Jerry Maguire and was
    # born in Syracuse?", "quel film a ete produit par Adam Sandler et realise par Dennis Dugan ?". A condition is the
    # words of one fact and one name; the things it keeps are those that fact links to that name, either way (the actors
    # of a film, the films of a director). Every word is read; one to three things kept by every condition, each said
    # with the facts that hold for it (Query.Holds); else nothing is said. What Wikidata lacks is not known: the things
    # said hold, others may hold too
    param([string[]] $Words, [string] $Language, [hashtable] $Facts)

    $query = $Facts['Query']
    if (-not $query.Contains('Holds')) { return $null }
    $holds = $query['Holds']
    $base = Get-LambekFactBase
    $small = @(@($Facts['Fillers']) + @($query['Determiners']) + @($(if ($query.Contains('By')) { $query['By'] })) | Where-Object { $_ })
    $fillers = [System.Collections.Generic.HashSet[string]]::new([string[]] $small, [StringComparer]::Ordinal)

    # The question word first: "which", "quel", "qui"
    $question = @(Find-LambekFactSpan -Words $Words -Phrases @(@($Facts['Questions']['what']) + @($Facts['Questions']['who'])) -Before 1)
    if ($question.Count -eq 0) { return $null }
    $mentions = @($base.Find(($Words -join ' ')))
    $mentions = @(@(Get-LambekFactOwned -Mentions $mentions -Words $Words -Facts $Facts -Language $Language) + $mentions)
    # The conditions, apart where "and" is said, not inside a name ("Jack and Jill")
    $ands = @(Find-LambekFactSpan -Words $Words -Phrases @($Facts['And']) | Where-Object {
            $at = $_.Start
            @($mentions | Where-Object { $_.Start -lt $at -and $at -lt $_.Start + $_.Length }).Count -eq 0
        })
    if ($ands.Count -eq 0) { return $null }
    $read = [bool[]]::new($Words.Count)
    foreach ($span in @($question) + @($ands)) { for ($k = $span.Start; $k -lt $span.Start + $span.Length; $k++) { $read[$k] = $true } }
    $segments = [System.Collections.Generic.List[object]]::new()
    $from = $question[0].Length
    foreach ($and in $ands) { $segments.Add(@($from, $and.Start)); $from = $and.Start + $and.Length }
    $segments.Add(@($from, $Words.Count))

    $relations = @($Facts['Relations'] | Where-Object { $holds.Contains("$($_['Property'])") })
    $conditions = [System.Collections.Generic.List[object]]::new()
    $cueWords = [System.Collections.Generic.List[string]]::new()
    foreach ($segment in $segments) {
        $first = $segment[0]
        $last = $segment[1]
        if ($last -le $first) { return $null }
        $readings = [System.Collections.Generic.List[object]]::new()
        foreach ($relation in $relations) {
            $property = "$($relation['Property'])"
            foreach ($cue in @(Find-LambekFactSpan -Words $Words -Phrases @($relation['Cues']) -From $first -To $last)) {
                $inside = @($mentions | Where-Object {
                        $_.Start -ge $first -and $_.Start + $_.Length -le $last -and -not $_.Surname -and
                        -not ($_.Start -lt $cue.Start + $cue.Length -and $cue.Start -lt $_.Start + $_.Length) -and
                        -not ($_.Length -eq 1 -and $fillers.Contains($_.Name))
                    } | Sort-Object { - $_.Length }, Start | Select-Object -First 1)
                if ($inside.Count -eq 0) { continue }
                $mention = $inside[0]
                # (either way: the values of the fact of the thing named, or the things whose fact is that thing)
                $kept = [ordered]@{}
                foreach ($thing in @($mention.Things)) {
                    foreach ($fact in @($thing.Values($property))) {
                        $value = $base.Thing($fact.Value)
                        if ($value -and $value.Labels.Count -gt 0 -and -not $kept.Contains($value.Id)) { $kept[$value.Id] = [pscustomobject]@{ Thing = $value; Subject = $thing; Value = $value } }
                    }
                    foreach ($subject in @($base.Having($property, $thing.Id))) {
                        if ($subject.Labels.Count -gt 0 -and -not $kept.Contains($subject.Id)) { $kept[$subject.Id] = [pscustomobject]@{ Thing = $subject; Subject = $subject; Value = $thing } }
                    }
                }
                if ($kept.Count -eq 0) { continue }
                $readings.Add([pscustomobject]@{ Property = $property; Cue = $cue; Mention = $mention; Kept = $kept; Relation = $relation })
            }
        }
        if ($readings.Count -eq 0) { return $null }
        # (one fact for the condition: the longest name, then the longest words of the fact)
        $longest = ($readings | Measure-Object -Property { $_.Mention.Length } -Maximum).Maximum
        $best = @($readings | Where-Object { $_.Mention.Length -eq $longest })
        $cueLongest = ($best | Measure-Object -Property { $_.Cue.Length } -Maximum).Maximum
        $best = @($best | Where-Object { $_.Cue.Length -eq $cueLongest })
        if (@($best | ForEach-Object Property | Sort-Object -Unique).Count -ne 1) { return $null }
        $condition = $best[0]
        foreach ($span in @($condition.Cue, $condition.Mention)) { for ($k = $span.Start; $k -lt $span.Start + $span.Length; $k++) { $read[$k] = $true } }
        foreach ($same in @($relations | Where-Object { "$($_['Property'])" -eq $condition.Property })) { foreach ($phrase in @($same['Cues'])) { $cueWords.Add("$phrase") } }
        $conditions.Add($condition)
    }

    # The kind of the things asked, right after the question word ("which movie", "quel film"); or the words of one of
    # the facts ("which actor" starred in it); the kinds of the things named ("the movie Jaws")
    $kind = $null
    $at = $question[0].Length
    foreach ($name in @($Facts['Kinds'].Keys | Sort-Object)) {
        foreach ($span in @(Find-LambekFactSpan -Words $Words -Phrases @($Facts['Kinds'][$name]))) {
            if ($read[$span.Start]) { continue }
            if ($span.Start -eq $at) { $kind = $name }
            for ($k = $span.Start; $k -lt $span.Start + $span.Length; $k++) { $read[$k] = $true }
        }
    }
    foreach ($span in @(Find-LambekFactSpan -Words $Words -Phrases @($cueWords) -From $at -Before ($at + 1))) {
        if (-not $read[$span.Start]) { for ($k = $span.Start; $k -lt $span.Start + $span.Length; $k++) { $read[$k] = $true } }
    }
    $left = @(for ($k = 0; $k -lt $Words.Count; $k++) { if (-not $read[$k] -and -not $fillers.Contains($Words[$k])) { $k } })
    if ($left.Count -gt 0) { return $null }

    # The things every condition keeps, of the kind asked
    $ids = @($conditions[0].Kept.Keys)
    foreach ($condition in @($conditions | Select-Object -Skip 1)) { $ids = @($ids | Where-Object { $condition.Kept.Contains($_) }) }
    if ($kind) { $ids = @($ids | Where-Object { $conditions[0].Kept[$_].Thing.Is($kind) }) }
    if ($ids.Count -eq 0 -or $ids.Count -gt 3) { return $null }

    $heads = @()
    $lines = @()
    foreach ($id in $ids) {
        $heads += $conditions[0].Kept[$id].Thing.Label($Language)
        foreach ($condition in $conditions) {
            $fact = $condition.Kept[$id]
            $female = @($fact.Subject.Values('P21') | Where-Object { $_.Value -in 'Q6581072', 'Q1052281' }).Count -gt 0
            $fill = @{ subject = $fact.Subject.Label($Language); value = $fact.Value.Label($Language); e = $(if ($female) { 'e' } else { '' }) }
            if (-not $fill.subject -or -not $fill.value) { return $null }
            $line = [regex]::Replace("$($holds[$condition.Property])", '\{(\w+)\}', { param($m) "$($fill[$m.Groups[1].Value])" })
            $core = "wikidata($($fact.Subject.Id), $($condition.Property), $($fact.Value.Id))"
            $entry = Add-LambekFactRead -Text ($line + $Facts['According'] + '.') -Language $Language -Core $core -Thing $fact.Subject.Id -Property $condition.Property -Bare "$line."
            $lines += $line
        }
    }
    $head = Join-LambekFactList -Items $heads -And $Facts['And']
    $reply = "$head : $($lines -join ' ; ')$($Facts['According'])."
    if ($Language -ne 'fr') { $reply = "${head}: $($lines -join '; ')$($Facts['According'])." }
    return [pscustomobject]@{ Language = $Language; Reply = $reply; Fact = $entry }
}
