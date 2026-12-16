function Get-LambekFactOwned {
    # A name made sure by the one it belongs to: "l'album Folklore de Taylor Swift" (two albums are called Folklore:
    # the one whose artist is Taylor Swift), and after it "son album Lover" (the one named before, said with a
    # possessive of the third person, as the treebanks tag it: Poss=Yes, Person[psor]=3). Only by a fact the language
    # can say (Facts.Relations), which is read too. One thing for that name, or the name is not made sure
    param([object[]] $Mentions, [string[]] $Words, [hashtable] $Facts, [string] $Language)

    $query = $Facts['Query']
    $links = @(@($query['Of']) + @($(if ($query.Contains('By')) { $query['By'] })) | Where-Object { $_ })
    $relations = @($Facts['Relations'] | Where-Object { -not ($_.Contains('Inverse') -and $_['Inverse']) -and "$($_['Property'])" -match '^P\d+$' })
    $model = Get-LambekFormModel -Language $Language
    $owned = [System.Collections.Generic.List[object]]::new()
    $owners = [System.Collections.Generic.List[object]]::new()
    # (the thing of the name that points at the owner by a fact said in the language; one such thing, one owner)
    $pair = {
        param([object[]] $Things, [object[]] $Of)
        $ids = @($Of | ForEach-Object Id)
        $found = @(foreach ($thing in $Things) {
                foreach ($relation in $relations) {
                    if (@(@($relation['Subject']) | Where-Object { $thing.Is($_) }).Count -eq 0) { continue }
                    foreach ($fact in @($thing.Values("$($relation['Property'])"))) {
                        if ($fact.Value -in $ids) { [pscustomobject]@{ Thing = $thing; Owner = @($Of | Where-Object Id -EQ $fact.Value)[0]; Relation = $relation } }
                    }
                }
            })
        if (@($found | ForEach-Object { "$($_.Thing.Id) $($_.Owner.Id)" } | Sort-Object -Unique).Count -ne 1) { return }
        $found[0]
    }
    foreach ($mention in @($Mentions | Where-Object { -not $_.Surname } | Sort-Object Start, { - $_.Length })) {
        $end = $mention.Start + $mention.Length
        $start = $mention.Start
        $found = $null
        $link = @(Find-LambekFactSpan -Words $Words -Phrases $links -From $end -Before ($end + 1))
        if ($link.Count -gt 0) {
            $after = $end + $link[0].Length
            $other = @($Mentions | Where-Object { $_.Start -eq $after -and -not $_.Surname } | Sort-Object Length -Descending | Select-Object -First 1)
            if ($other.Count -gt 0) {
                $found = & $pair $mention.Things $other[0].Things
                if ($found) { $end = $after + $other[0].Length; $owners.Add($found.Owner) }
            }
        }
        if (-not $found -and $owners.Count -gt 0 -and $model) {
            # (the possessive, right before the name or before the kind of thing it names: "son album Lover")
            $kinds = @($mention.Things | ForEach-Object { @($_.Kinds) } | Sort-Object -Unique | ForEach-Object { @($Facts['Kinds'][$_]) } | Where-Object { $_ })
            $at = $mention.Start - 1
            if ($at -ge 1 -and $Words[$at] -in $kinds) { $at-- }
            $tags = $null
            if ($at -ge 0 -and $model.Tags.TryGetValue($Words[$at], [ref] $tags) -and
                @($tags | Where-Object { $_ -match '(^|\|)Poss=Yes(\||$)' -and $_ -match '(^|\|)Person(\[psor\])?=3(\||$)' }).Count -gt 0 -and
                @($owners | ForEach-Object Id | Sort-Object -Unique).Count -eq 1) {
                $found = & $pair $mention.Things @($owners[0])
                if ($found) { $start = $at }
            }
        }
        if (-not $found) { continue }
        $owned.Add([pscustomobject]@{
                Start = $start; Length = $end - $start; Name = ($Words[$start..($end - 1)] -join ' '); Things = [LambekThing[]] @($found.Thing)
                Surname = $false; Owner = $found.Owner; Relation = $found.Relation
            })
    }
    return $owned.ToArray()
}
