function ConvertTo-LambekCategoryClause {
    param([string[]] $Atoms, [scriptblock] $Index, [switch] $Not)

    # What a term says, as clauses that must all hold: each property alone ("chat", "noir": one clause each), and one of
    # several kinds, "or:chat;chien", as one clause that one of them holds (with a kind of several words, chat&noir, one
    # clause for each way of taking one word from each). Said not: one clause that one of its properties does not hold,
    # one of several kinds taken as none of them
    $plain = [System.Collections.Generic.List[int]]::new()
    $either = [System.Collections.Generic.List[object]]::new()
    foreach ($atom in $Atoms) {
        if ("$atom".StartsWith('or:')) { $either.Add(@("$atom".Substring(3) -split ';' | ForEach-Object { , [int[]] @($_ -split '&' | ForEach-Object { & $Index $_ }) })) }
        else { $plain.Add((& $Index $atom)) }
    }
    # (one clause for each way of taking one from each list: "a or b" with "c or d" is four clauses... of one
    # literal from each)
    $product = {
        param([object[]] $lists)
        $out = [System.Collections.Generic.List[int[]]]::new()
        $out.Add([int[]] @())
        foreach ($list in $lists) {
            $next = [System.Collections.Generic.List[int[]]]::new()
            foreach ($done in $out) { foreach ($more in $list) { $next.Add([int[]] (@($done) + @($more) | Select-Object -Unique)) } }
            $out = $next
        }
        , $out.ToArray()
    }
    if (-not $Not) {
        $clauses = [System.Collections.Generic.List[int[]]]::new()
        foreach ($literal in $plain) { $clauses.Add([int[]] @($literal)) }
        foreach ($alternatives in $either) {
            foreach ($clause in (& $product @(foreach ($alternative in $alternatives) { , [object[]] @($alternative | ForEach-Object { , [int[]] @($_) }) }))) { $clauses.Add($clause) }
        }
        return , $clauses.ToArray()
    }
    # Not: one of the properties fails. Each part as clauses of its own (a property: one clause, its opposite; one of
    # several kinds: none of them, one clause each), then one clause for each way of taking one clause from each part
    $parts = [System.Collections.Generic.List[object]]::new()
    foreach ($literal in $plain) { $parts.Add([object[]] @(, [int[]] @(- $literal))) }
    foreach ($alternatives in $either) { $parts.Add([object[]] @(foreach ($alternative in $alternatives) { , [int[]] @($alternative | ForEach-Object { - $_ }) })) }
    return , (& $product $parts.ToArray())
}
