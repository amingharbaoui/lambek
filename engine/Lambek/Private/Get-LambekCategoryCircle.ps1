function Get-LambekCategoryCircle {
    param([object[]] $Items, [string] $Language)

    # What a word is a kind of, from the dictionary learned (WordNet and its wordnets): told "Minou est un siamois" and
    # "tous les chats sont noirs", the dictionary says a siamois is a kind of chat, so the rule about chats is about
    # Minou too. Only the way up is followed (every chat is an animal, not every animal a chat), so what is added is
    # always true where the dictionary is right; it is said in the answer, and kept apart from what was told
    # (the kinds of a word are in the dictionary and nowhere else: without it, the words learned know no kinds)
    $dictionary = Get-LambekDictionary -Language $Language
    if ($dictionary -isnot [LambekDictionary]) { return }
    # What is said of someone, and what the rules are about: a rule is only brought nearer, never made up
    $below = [System.Collections.Generic.List[string]]::new()
    $above = [System.Collections.Generic.List[string]]::new()
    # What each one is already said to be, and which kind the rules told already lead from one to another
    # ("toutes les roses sont des fleurs"): the dictionary fills a gap, it never takes the place of a sentence told
    $said = @{}
    $leads = @{}
    $asked = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $spoken = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($item in $Items) {
        if ($item.Kind -in 'is', 'isnot', 'askis' -and $item.Individual -and $item.Predicate) {
            # (each of several kinds one is said to be one of is looked up too: "un siamois ou un persan")
            foreach ($atom in @($item.Predicate.Atoms)) { if ("$atom") { foreach ($one in (Get-LambekCategoryAtomPart -Atom "$atom")) { $below.Add("$one") } } }
            if ($item.Kind -eq 'is') {
                $who = "$($item.Individual.Key)"
                if (-not $said.ContainsKey($who)) { $said[$who] = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal) }
                foreach ($atom in @($item.Predicate.Atoms)) { if ("$atom") { [void] $said[$who].Add("$atom") } }
            }
        }
        if ($item.Kind -in 'all', 'no', 'some', 'somenot' -and $item.Subject) {
            foreach ($atom in @($item.Subject.Atoms)) { if ("$atom") { $above.Add("$atom") } }
            # (what was told of two kinds, whatever it says, "aucun musicien n'est un artiste", "certains musiciens
            # sont des artistes": the dictionary is never asked of those two, the sentence told is what holds of them)
            if ($item.Predicate) {
                foreach ($a in @($item.Subject.Atoms)) { foreach ($b in @($item.Predicate.Atoms)) { if ("$a" -and "$b") { [void] $spoken.Add("$a`t$b"); [void] $spoken.Add("$b`t$a") } } }
            }
        }
        # (and the kind a question asks of: "Rex est-il un animal ?" after "Rex est un chien", "les chiens sont-ils des
        # animaux ?"; the dictionary says a chien is an animal, and it is said so in the answer)
        if ("$($item.Kind)".StartsWith('ask') -and $item.Predicate -and -not $item.Verb) {
            foreach ($atom in @($item.Predicate.Atoms)) { if ("$atom") { foreach ($one in (Get-LambekCategoryAtomPart -Atom "$atom")) { $above.Add("$one"); [void] $asked.Add("$one") } } }
        }
        if ($item.Kind -in 'askall', 'asksome', 'askno' -and $item.Subject) {
            foreach ($atom in @($item.Subject.Atoms)) { if ("$atom") { $below.Add("$atom") } }
        }
        # (only "every one of a kind is" carries from one kind to another, and only a rule that always holds)
        if ($item.Kind -eq 'all' -and $item.Subject -and $item.Predicate -and -not ($item.PSObject.Properties['Default'] -and $item.Default)) {
            foreach ($from in @($item.Subject.Atoms)) {
                if (-not "$from") { continue }
                if (-not $leads.ContainsKey("$from")) { $leads["$from"] = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal) }
                foreach ($to in @($item.Predicate.Atoms)) { if ("$to") { [void] $leads["$from"].Add("$to") } }
            }
        }
    }
    # Whether the rules told already lead from one kind to another, by however many steps
    $reaches = {
        param([string] $from, [string] $to)
        $seenHere = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $queue = [System.Collections.Generic.Queue[string]]::new()
        $queue.Enqueue($from)
        [void] $seenHere.Add($from)
        while ($queue.Count -gt 0) {
            $step = $queue.Dequeue()
            if (-not $leads.ContainsKey($step)) { continue }
            foreach ($next in $leads[$step]) {
                if ($next -ceq $to) { return $true }
                if ($seenHere.Add($next)) { $queue.Enqueue($next) }
            }
        }
        return $false
    }
    # (the same two words are asked about again and again in a conversation: the way up is walked once)
    if ($null -eq $script:CategoryCircles) { $script:CategoryCircles = @{} }
    $up = {
        param([string] $from, [string] $to)
        $key = "$Language`t$from`t$to"
        if (-not $script:CategoryCircles.ContainsKey($key)) {
            $script:CategoryCircles[$key] = $dictionary.Under($from, $to, $Language, 'n', $script:CategoryCircleSenses, $script:CategoryCircleHops)
        }
        return $script:CategoryCircles[$key] -gt 0
    }
    # (the kinds the rules told lead to from one, by however many steps)
    $reached = {
        param([string] $from)
        $found = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $queue = [System.Collections.Generic.Queue[string]]::new()
        $queue.Enqueue($from)
        while ($queue.Count -gt 0) {
            $step = $queue.Dequeue()
            if (-not $leads.ContainsKey($step)) { continue }
            foreach ($next in $leads[$step]) { if ($found.Add($next)) { $queue.Enqueue($next) } }
        }
        return , $found
    }
    $pairs = [System.Collections.Generic.List[object]]::new()
    foreach ($under in @($below | Select-Object -Unique)) { foreach ($over in @($above | Select-Object -Unique)) { $pairs.Add(@($under, $over)) } }
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    for ($p = 0; $p -lt $pairs.Count; $p++) {
        $under = "$($pairs[$p][0])"
        $over = "$($pairs[$p][1])"
        if ($under -ceq $over -or -not $seen.Add("$under`t$over")) { continue }
        & {
            # What was told comes first: someone already said to be both, or rules told that already lead from the one
            # to the other, need no dictionary. An answer must rest on the sentences the user told, not on a word in a book
            if (@($said.Values | Where-Object { $_.Contains($under) -and $_.Contains($over) }).Count -gt 0) { return }
            if (& $reaches $under $over) { return }
            if ($spoken.Contains("$under`t$over")) { return }
            # (a kind asked of is reached through the rules told where they go part of the way: "tous les chats sont
            # des mammiferes", asked "tous les chats sont-ils des animaux ?", the dictionary is asked of mammiferes
            # and animaux, not of chats and animaux; "elke hond is een dier", asked of a teckel, of teckel and hond)
            if ($asked.Contains($over)) {
                $mids = @((& $reached $under) | Where-Object { $_ -cne $over })
                $through = @($mids | Where-Object { & $up $_ $over })
                if ($through.Count -gt 0) {
                    foreach ($mid in $through) { $pairs.Add(@($mid, $over)) }
                    return
                }
                $from = @($leads.Keys | Where-Object { $_ -cne $under -and (& $reaches $_ $over) -and (& $up $under $_) })
                if ($from.Count -gt 0) {
                    foreach ($kind in $from) { $pairs.Add(@($under, $kind)) }
                    return
                }
            }
            if (-not (& $up $under $over)) { return }
            [pscustomobject]@{
                Kind = 'all'; Quantifier = ''; Individual = $null; Verb = $false; Member = $false; Default = $false
                Subject = [pscustomobject]@{ Atoms = @($under) }
                Predicate = [pscustomobject]@{ Atoms = @($over) }
                Written = [pscustomobject]@{ Subject = $under; Predicate = $over; Object = '' }
                Circle = [pscustomobject]@{ Under = $under; Above = $over }
            }
        }
    }
}
