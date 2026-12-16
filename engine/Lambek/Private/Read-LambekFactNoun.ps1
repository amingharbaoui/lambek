function Read-LambekFactNoun {
    # A thing named by what it is, at a place of the question: the value of a fact of another thing ("l'auteur de
    # Germinal", "the capital of the most populous country in Africa"), or the most of a kind ("la ville la plus peuplee
    # du Japon"). With the sentences that say how it was found, each one read in Wikidata
    param([string[]] $Words, [int] $At, [string] $Language, [hashtable] $Facts, [int] $Depth)

    $base = Get-LambekFactBase
    $query = $Facts['Query']
    $i = $At
    if ($i -lt $Words.Count -and $Words[$i] -in @($query['Determiners'])) { $i++ }
    if ($i -ge $Words.Count) { return $null }

    # The value of a fact: "l'auteur de", "the director of"
    foreach ($relation in @($Facts['Relations'] | Where-Object { $_.Contains('Role') -and -not ($_.Contains('Inverse') -and $_['Inverse']) })) {
        $role = @(Find-LambekFactSpan -Words $Words -Phrases @($relation['Role']) -From $i -Before ($i + 1))
        if ($role.Count -eq 0) { continue }
        $j = $i + $role[0].Length
        # (after "de la", the name, or the name that starts with "la": "de la France", "de la Joconde")
        $inner = $null
        foreach ($of in @($query['Of'] | ForEach-Object { , @("$_" -split ' ') } | Sort-Object { - $_.Count })) {
            if ($j + $of.Count -gt $Words.Count -or (@($Words[$j..($j + $of.Count - 1)]) -join ' ') -ne ($of -join ' ')) { continue }
            $inner = Read-LambekFactName -Words $Words -At ($j + $of.Count) -Kinds @($relation['Subject']) -Language $Language -Facts $Facts -Depth $Depth
            if ($inner) { break }
        }
        if (-not $inner) { continue }
        $values = @($inner.Thing.Values("$($relation['Property'])") | ForEach-Object { $base.Thing($_.Value) } | Where-Object { $_ -and $_.Labels.Count -gt 0 })
        if ($values.Count -ne 1) { return $null }
        # Said as the reading of that one fact says it
        $mention = [pscustomobject]@{ Name = [LambekFacts]::Plain($inner.Thing.Label($Language)); Length = $inner.End - $inner.Start; Surname = $false }
        # (the small words said before a thing named by what it is are not those of its name: "du [pays le plus peuple]")
        $start = $(if (@($inner.Lines).Count -gt 0) { 0 } else { $inner.Start })
        $candidate = [pscustomobject]@{ Relation = $relation; Mention = $mention; Start = $start; Things = @($inner.Thing); Object = $null; Inverse = $false }
        $said = Get-LambekFactReply -Candidate $candidate -Base $base -Facts $Facts -Language $Language -Words $Words
        if (-not $said) { return $null }
        $entry = Add-LambekFactRead -Text $said.Reply -Language $Language -Core $said.Core -Thing $inner.Thing.Id -Property "$($relation['Property'])" -Bare $said.Bare
        return [pscustomobject]@{ Thing = $values[0]; Start = $At; End = $inner.End; Lines = @(@($inner.Lines) + @($said.Reply)); Fact = $entry }
    }

    # The most of a kind: "la ville la plus peuplee du Japon", "la plus grande ville d'Allemagne", "the most populous
    # country in South America"
    foreach ($entry in @($query['Superlatives'])) {
        foreach ($kind in @($entry['Kinds'])) {
            $nouns = @($Facts['Kinds'][$kind])
            $end = -1
            $noun = @(Find-LambekFactSpan -Words $Words -Phrases $nouns -From $i -Before ($i + 1))
            if ($noun.Count -gt 0) {
                $j = $i + $noun[0].Length
                $most = @(Find-LambekFactSpan -Words $Words -Phrases @($entry['Words']) -From $j -Before ($j + 1))
                if ($most.Count -gt 0) { $end = $j + $most[0].Length }
            }
            if ($end -lt 0) {
                $most = @(Find-LambekFactSpan -Words $Words -Phrases @($entry['Words']) -From $i -Before ($i + 1))
                if ($most.Count -gt 0) {
                    $j = $i + $most[0].Length
                    $noun = @(Find-LambekFactSpan -Words $Words -Phrases $nouns -From $j -Before ($j + 1))
                    if ($noun.Count -gt 0) { $end = $j + $noun[0].Length }
                }
            }
            if ($end -lt 0) { continue }
            $most = Get-LambekFactMost -Words $Words -At $end -Entry $entry -Kind $kind -Language $Language -Facts $Facts
            if (-not $most) { return $null }
            return [pscustomobject]@{ Thing = $most.Thing; Start = $At; End = $most.End; Lines = @($most.Line); Fact = $most.Fact }
        }
    }
    return $null
}
