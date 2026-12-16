function Get-LambekWordTensor {
    param([LambekMeaning] $Model, [pscustomobject] $Pack, [string] $Word, [object[]] $Simple)

    # A verb: its s is each action it names, each object slot the kinds that action takes. The s may stand anywhere
    # in the type: first for an imperative (s o^l), last for a verb at the end of the sentence (o^r s, Dutch, German)
    $sentence = -1
    for ($k = 0; $k -lt $Simple.Count; $k++) { if ($Simple[$k].Base -eq 's' -and $Simple[$k].Order -eq 0) { $sentence = $k; break } }
    if ($sentence -ge 0) {
        $actions = @($Pack.Actions | Where-Object { $Word -in $_.Verbs })
        if ($actions.Count -eq 0) { return $null }
        $rows = [System.Collections.Generic.List[int[]]]::new()
        foreach ($action in $actions) {
            $partial = [System.Collections.Generic.List[int[]]]::new()
            $partial.Add([int[]] @())
            for ($k = 0; $k -lt $Simple.Count; $k++) {
                $base = $Simple[$k].Base
                if ($k -eq $sentence) { $allowed = @($Model.Index('s', $action.Id)) }
                else {
                    $allowed = @(0..($Model.Size($base) - 1))
                    if ($action.ContainsKey('Objects') -and $action.Objects.ContainsKey($base)) {
                        $allowed = @($action.Objects[$base] | ForEach-Object { $Model.Index($base, $_) } | Where-Object { $_ -ge 0 })
                    }
                }
                $next = [System.Collections.Generic.List[int[]]]::new()
                foreach ($row in $partial) { foreach ($value in $allowed) { $next.Add([int[]] (@($row) + $value)) } }
                $partial = $next
            }
            foreach ($row in $partial) { $rows.Add($row) }
        }
        return , $rows.ToArray()
    }

    # A noun of a known kind: only that kind on its object slot
    if ($Simple.Count -eq 1 -and $Pack.PSObject.Properties['Sorts'] -and $Pack.Sorts -and $Pack.Sorts.ContainsKey($Simple[0].Base)) {
        $base = $Simple[0].Base
        $kinds = @($Pack.Sorts[$base].Keys | Where-Object { $Word -in @($Pack.Sorts[$base][$_]) })
        if ($kinds.Count -eq 0) { return $null }
        return , [int[][]] @($kinds | ForEach-Object { , [int[]] @($Model.Index($base, $_)) })
    }
    return $null
}
