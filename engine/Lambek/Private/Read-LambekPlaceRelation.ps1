function Read-LambekPlaceRelation {
    param([string] $Text, [System.Collections.IDictionary] $Places, [string] $Name)

    # Where: "a cote de Bob", "juste a gauche d'Alice", "entre Bob et Chloe", "au milieu", "tout a droite"
    $just = Find-LambekPhraseAtStart -Text $Text -Phrases @($Places['Just'])
    if ($just) { $Text = $just.Rest }
    $and = (@($Places['And']) | ForEach-Object { [regex]::Escape($_) }) -join '|'
    $make = { param($kind, $b, $c, $position) [pscustomobject]@{ Kind = $kind; A = $null; B = $b; C = $c; Position = $position; Negated = $false } }
    $between = Find-LambekPhraseAtStart -Text $Text -Phrases @($Places['Between'])
    if ($between) {
        $two = [regex]::Match($between.Rest, "^(?<b>$Name)\s+(?:$and)\s+(?<c>$Name)$")
        if ($two.Success -and -not $just) { return & $make 'between' $two.Groups['b'].Value $two.Groups['c'].Value 0 }
        return $null
    }
    foreach ($pair in @(@('Left', 'left'), @('Right', 'right'), @('Next', 'next'))) {
        $found = Find-LambekPhraseAtStart -Text $Text -Phrases @($Places[$pair[0]])
        if (-not $found) { continue }
        if ($found.Rest -cnotmatch "^$Name$") { return $null }
        $kind = $pair[1]
        if ($just -and $kind -ne 'next') { $kind = "just$kind" }
        return & $make $kind $found.Rest $null 0
    }
    if ($just) { return $null }
    foreach ($pair in @(@('Middle', 'middle', 0), @('End', 'end', 0), @('First', 'at', 1), @('Last', 'last', 0), @('LeftAlone', 'at', 1), @('RightAlone', 'last', 0))) {
        $found = Find-LambekPhraseAtStart -Text $Text -Phrases @($Places[$pair[0]])
        if ($found -and -not $found.Rest) { return & $make $pair[1] $null $null $pair[2] }
    }
    return $null
}
