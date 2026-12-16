function Get-LambekNounKind {
    param([string] $Noun)

    # A woman, a man, a person, or something else. A person: the first sense of the noun has "person" among its
    # hypernyms in WordNet. A woman or a man: the French words of that same sense (WOLF) are feminine or masculine
    # in Lefff ("sister" is "soeur", feminine). The two dictionaries answer together what neither says alone
    if ($null -eq $script:NounKinds) { $script:NounKinds = @{} }
    if ($script:NounKinds.ContainsKey($Noun)) { return $script:NounKinds[$Noun] }
    $dictionary = Get-LambekDictionary -Language 'en'
    $kind = 'thing'
    $first = @()
    if ($dictionary) { $first = @($dictionary.Senses($Noun, 'en', 'n') | Select-Object -First 1) }
    if ($first.Count -gt 0) {
        $people = @{}
        foreach ($word in 'person', 'female', 'male') { foreach ($synset in @($dictionary.Senses($word, 'en', 'n'))) { $people[$synset] = $true } }
        $seen = @{}
        $todo = [System.Collections.Generic.Queue[object]]::new()
        $todo.Enqueue(@($first[0], 0))
        $person = $false
        while ($todo.Count -gt 0 -and -not $person) {
            $item = $todo.Dequeue()
            if ($seen.ContainsKey($item[0]) -or $item[1] -gt 12) { continue }
            $seen[$item[0]] = $true
            if ($people.ContainsKey($item[0])) { $person = $true; break }
            foreach ($link in @($dictionary.Links($item[0]))) {
                if ($link -like 'hyper:*' -or $link -like 'inst:*') { $todo.Enqueue(@($link.Substring($link.IndexOf(':') + 1), $item[1] + 1)) }
            }
        }
        if ($person) {
            $kind = 'person'
            $french = Get-LambekDictionary -Language 'fr'
            if ($french) {
                $tags = @(foreach ($member in @($dictionary.Members($first[0], 'fr'))) {
                        $french.Lemmas($member, 'fr') | Where-Object { $_.Pos -eq 'n' } | ForEach-Object { "$($_.Tag)" }
                    })
                $feminine = @($tags | Where-Object { $_ -match '^f' }).Count
                $masculine = @($tags | Where-Object { $_ -match '^m' }).Count
                if ($feminine -gt 0 -and $masculine -eq 0) { $kind = 'female' }
                elseif ($masculine -gt 0 -and $feminine -eq 0) {
                    # French says the masculine for anyone ("le patron", "le professeur"): a man only when WordNet
                    # gives the sense an opposite that is a woman ("brother" and "sister", "man" and "woman")
                    foreach ($link in @($dictionary.Links($first[0]) | Where-Object { $_ -like 'anti:*' })) {
                        $other = $link.Substring($link.IndexOf(':') + 1)
                        $opposite = @(foreach ($member in @($dictionary.Members($other, 'fr'))) { $french.Lemmas($member, 'fr') | Where-Object { $_.Pos -eq 'n' } | ForEach-Object { "$($_.Tag)" } })
                        if (@($opposite | Where-Object { $_ -match '^f' }).Count -gt 0 -and @($opposite | Where-Object { $_ -match '^m' }).Count -eq 0) { $kind = 'male' }
                    }
                }
            }
        }
    }
    $script:NounKinds[$Noun] = $kind
    return $kind
}
