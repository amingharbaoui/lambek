function Select-LambekCategoryReached {
    param([object[]] $Premises, [object] $Ask)

    # The premises a question reaches: those that share a word or a one named with it, and those that share one with
    # them, as far as it goes ("Tom est-il gris ?" reaches "Tom est un chat" by Tom, then "tous les chats sont gris" by
    # chat; never "Rex est noir"). What shares nothing with the question can neither give it nor take it back
    $keysOf = {
        param($item)
        $found = [System.Collections.Generic.List[string]]::new()
        foreach ($name in 'Subject', 'Predicate', 'Object') {
            if (-not $item.PSObject.Properties[$name] -or -not $item.$name -or -not $item.$name.PSObject.Properties['Atoms']) { continue }
            foreach ($atom in @($item.$name.Atoms)) {
                if (-not "$atom") { continue }
                foreach ($one in (Get-LambekCategoryAtomPart -Atom "$atom")) { foreach ($word in @("$one" -split '&' | Where-Object { $_ })) { $found.Add("a:$word") } }
            }
        }
        if ($item.PSObject.Properties['Individual'] -and $item.Individual) { $found.Add("i:$($item.Individual.Key)") }
        return , $found.ToArray()
    }
    $reach = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($key in (& $keysOf $Ask)) { [void] $reach.Add($key) }
    $keys = @(foreach ($premise in $Premises) { , (& $keysOf $premise.Item) })
    $taken = [System.Collections.Generic.HashSet[int]]::new()
    do {
        $more = $false
        for ($i = 0; $i -lt $Premises.Count; $i++) {
            if ($taken.Contains($i)) { continue }
            # (one that shares no word with anything is kept: nothing says it is apart)
            if (@($keys[$i]).Count -eq 0 -or @($keys[$i] | Where-Object { $reach.Contains($_) }).Count -gt 0) {
                [void] $taken.Add($i)
                foreach ($key in @($keys[$i])) { [void] $reach.Add($key) }
                $more = $true
            }
        }
    } while ($more)
    return @($taken | Sort-Object)
}
