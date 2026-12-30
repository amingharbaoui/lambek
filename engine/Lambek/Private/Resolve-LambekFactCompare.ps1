function Resolve-LambekFactCompare {
    # Two things compared by the date of one fact: "Mozart est-il ne avant Beethoven ?" (yes or no), "Folklore est-il
    # sorti avant ou apres Lover ?" (which), "qui est le plus age, Victor Hugo ou Balzac ?" (one of the two)
    param([string[]] $Words, [bool] $Asked, [string] $Language, [hashtable] $Facts)

    $base = Get-LambekFactBase
    $query = $Facts['Query']
    $fillers = [System.Collections.Generic.HashSet[string]]::new([string[]] @($Facts['Fillers']), [StringComparer]::Ordinal)
    $comparison = $null
    $span = $null
    foreach ($entry in @($query['Compare'])) {
        $found = @(Find-LambekFactSpan -Words $Words -Phrases @($entry['Words']))
        if ($found.Count -gt 0) { $comparison = $entry; $span = $found[0]; break }
    }
    if (-not $comparison) { return $null }
    $read = [bool[]]::new($Words.Count)
    for ($k = $span.Start; $k -lt $span.Start + $span.Length; $k++) { $read[$k] = $true }

    # The fact compared: said by the words ("ne", "sorti", "publie"), or by the comparison itself ("le plus age")
    $relations = @($Facts['Relations'] | Where-Object { @($_['Asks']) -contains 'when' -and -not ($_.Contains('Inverse') -and $_['Inverse']) })
    $chosen = @()
    if ($comparison.Contains('Property')) { $chosen = @($relations | Where-Object { "$($_['Property'])" -eq "$($comparison['Property'])" }) }
    else {
        foreach ($relation in $relations) {
            $cues = @(Find-LambekFactSpan -Words $Words -Phrases @($relation['Cues']) | Where-Object { -not $read[$_.Start] })
            if ($cues.Count -gt 0) { $chosen += $relation }
        }
    }
    if ($chosen.Count -eq 0) { return $null }

    $mentions = @($base.Find(($Words -join ' ')))
    # (a name made sure by the one it belongs to: "l'album Folklore de Taylor Swift", "son album Lover")
    $mentions = @(@(Get-LambekFactOwned -Mentions $mentions -Words $Words -Facts $Facts -Language $Language) + $mentions)
    foreach ($relation in $chosen) {
        $marks = [bool[]] $read.Clone()
        foreach ($cue in @(Find-LambekFactSpan -Words $Words -Phrases @($relation['Cues']))) {
            if ($marks[$cue.Start]) { continue }
            for ($k = $cue.Start; $k -lt $cue.Start + $cue.Length; $k++) { $marks[$k] = $true }
        }
        # Two names, the longest at each place, apart from each other and from the words read
        $names = [System.Collections.Generic.List[object]]::new()
        foreach ($mention in @($mentions | Sort-Object Start, { - $_.Length })) {
            $free = $true
            for ($k = $mention.Start; $k -lt $mention.Start + $mention.Length; $k++) { if ($marks[$k]) { $free = $false; break } }
            if (-not $free) { continue }
            if ($mention.Length -eq 1 -and $fillers.Contains($mention.Name)) { continue }
            $thing = Select-LambekFactThing -Mention $mention -Kinds @($relation['Subject'])
            if (-not $thing) { continue }
            $names.Add([pscustomobject]@{ Mention = $mention; Thing = $thing })
            for ($k = $mention.Start; $k -lt $mention.Start + $mention.Length; $k++) { $marks[$k] = $true }
        }
        if ($names.Count -ne 2 -or $names[0].Thing.Id -eq $names[1].Thing.Id) { continue }
        # (two names with no word between are one name that is not known as such: "Little Mix" is no Little and no Mix)
        if ($names[0].Mention.Start + $names[0].Mention.Length -eq $names[1].Mention.Start) { continue }
        # Every other word: a question word, "ou", the kind of the things, small words
        $question = $false
        $others = @($Facts['Questions'].Values | ForEach-Object { @($_) })
        foreach ($other in @(Find-LambekFactSpan -Words $Words -Phrases $others)) {
            if ($marks[$other.Start]) { continue }
            $question = $true
            for ($k = $other.Start; $k -lt $other.Start + $other.Length; $k++) { $marks[$k] = $true }
        }
        $small = @(@($query['Or']) + @(@($relation['Subject']) | ForEach-Object { @($Facts['Kinds'][$_]) }))
        foreach ($other in @(Find-LambekFactSpan -Words $Words -Phrases $small)) {
            if ($marks[$other.Start]) { continue }
            for ($k = $other.Start; $k -lt $other.Start + $other.Length; $k++) { $marks[$k] = $true }
        }
        $left = @(for ($k = 0; $k -lt $Words.Count; $k++) { if (-not $marks[$k] -and -not $fillers.Contains($Words[$k])) { $k } })
        if ($left.Count -gt 0 -or -not ($question -or $Asked)) { continue }

        # The dates, one for each, compared as far as both are known
        $property = "$($relation['Property'])"
        $dates = @($names | ForEach-Object { @($_.Thing.Values($property)) })
        if ($dates.Count -ne 2) { return $null }
        $order = Compare-LambekFactDate -First $dates[0] -Second $dates[1]
        if ($null -eq $order -or $order -eq 0) { return $null }
        $lines = @()
        foreach ($name in $names) {
            if (-not (Add-LambekFactOwner -Mention $name.Mention -Language $Language -Facts $Facts -Words $Words)) { return $null }
            $mention = [pscustomobject]@{ Name = $name.Mention.Name; Length = $name.Mention.Length; Surname = $false }
            $candidate = [pscustomobject]@{ Relation = $relation; Mention = $mention; Start = $name.Mention.Start; Things = @($name.Thing); Object = $null; Inverse = $false }
            $said = Get-LambekFactReply -Candidate $candidate -Base $base -Facts $Facts -Language $Language -Words $Words
            if (-not $said) { return $null }
            $fact = Add-LambekFactRead -Text $said.Reply -Language $Language -Core $said.Core -Thing $name.Thing.Id -Property $property -Bare $said.Bare
            $lines += "$($said.Bare)".TrimEnd('.')
        }
        $head = switch ("$($comparison['Order'])") {
            'before' { $(if ($order -lt 0) { $Facts['Yes'] } else { $Facts['No'] }) }
            'after' { $(if ($order -gt 0) { $Facts['Yes'] } else { $Facts['No'] }) }
            'which' { $(if ($order -lt 0) { $query['SayBefore'] } else { $query['SayAfter'] }) }
            'earliest' { $names[$(if ($order -lt 0) { 0 } else { 1 })].Thing.Label($Language) }
            'latest' { $names[$(if ($order -gt 0) { 0 } else { 1 })].Thing.Label($Language) }
        }
        if (-not $head) { return $null }
        # (inside the sentence, without their capital, but a name keeps its own)
        for ($k = 0; $k -lt 2; $k++) {
            if ($lines[$k].Length -gt 0 -and -not $lines[$k].StartsWith($names[$k].Thing.Label($Language))) { $lines[$k] = $lines[$k].Substring(0, 1).ToLowerInvariant() + $lines[$k].Substring(1) }
        }
        $reply = "$head : $($lines[0]) ; $($lines[1])$($Facts['According'])."
        if ($Language -ne 'fr') { $reply = "${head}: $($lines[0]); $($lines[1])$($Facts['According'])." }
        return [pscustomobject]@{ Language = $Language; Reply = $reply; Fact = $fact }
    }
    return $null
}
