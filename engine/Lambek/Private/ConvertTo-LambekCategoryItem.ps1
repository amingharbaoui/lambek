function ConvertTo-LambekCategoryItem {
    param([string] $Kind, [System.Text.RegularExpressions.Match] $Match, [string] $Language, [switch] $Listener, [switch] $Member)

    # What the parts of a sentence are: the quantifier, the kind of things, the one named, what is said of them.
    # Parts side by side ("is my sister a student", "tous les chats de ma soeur aiment le lait") are cut where they all
    # read: the first cut that does, from the left
    $groups = $Match.Groups
    $group = { param($name) if ($groups[$name].Success) { $groups[$name] } else { $null } }
    $values = @{}
    foreach ($name in 'q', 's', 'n', 'p', 'v', 'o') { $found = & $group $name; if ($found) { $values[$name] = $found.Value } }
    $next = { param($a, $b) $a -and $b -and $a.Index + $a.Length + 1 -eq $b.Index }
    $who = $(if (& $group 's') { 's' } elseif (& $group 'n') { 'n' } else { $null })
    $cuts = @($values)
    if ($who -and (& $next (& $group $who) (& $group 'p'))) {
        $span = "$($values[$who]) $($values['p'])"
        $cuts = @(foreach ($space in [regex]::Matches($span, ' ')) {
                $cut = $values.Clone()
                $cut[$who] = $span.Substring(0, $space.Index)
                $cut['p'] = $span.Substring($space.Index + 1)
                $cut
            })
    }
    elseif ($who -and (& $next (& $group $who) (& $group 'v'))) {
        # (the verb is one word; what follows it right away is its object)
        $span = "$($values[$who]) $($values['v'])"
        $tail = $(if (& $next (& $group 'v') (& $group 'o')) { " $($values['o'])" } else { '' })
        $parts = @(($span + $tail) -split ' ')
        $cuts = @(for ($j = 1; $j -lt $parts.Count; $j++) {
                if (-not $tail -and $j -ne $parts.Count - 1) { continue }
                $cut = $values.Clone()
                $cut[$who] = ($parts[0..($j - 1)] -join ' ')
                $cut['v'] = $parts[$j]
                if ($tail) { if ($j -lt $parts.Count - 1) { $cut['o'] = ($parts[($j + 1)..($parts.Count - 1)] -join ' ') } else { $cut.Remove('o') } }
                $cut
            })
    }
    foreach ($cut in $cuts) {
        $item = Read-LambekCategoryPart -Kind $Kind -Values $cut -Language $Language -Listener:$Listener -Member:$Member
        if ($item) { return $item }
    }
    return $null
}
