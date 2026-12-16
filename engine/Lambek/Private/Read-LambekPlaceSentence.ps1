function Read-LambekPlaceSentence {
    param([string] $Sentence, [string] $Language, [switch] $Question)

    # One sentence of a problem of places: who is in the row, where one is, or a question about the row
    $places = (Get-LambekLexicon -Language $Language).Dialogue['Problems']['Places']
    $name = '\p{Lu}[\p{Ll}\p{Lu}-]*'
    $alt = { param($list) (@($list | Where-Object { $_ } | Sort-Object { -$_.Length } | ForEach-Object { ConvertTo-LambekPhrasePattern -Phrase $_ }) -join '|') }

    # "dans quel ordre sont-ils assis ?"
    if ([regex]::IsMatch($Sentence, "(?i)$(& $alt $places['Order'])")) { return [pscustomobject]@{ Kind = 'placequestion'; Ask = 'order' } }
    # "ou est assise Alice ?"
    $where = Find-LambekPhraseAtStart -Text $Sentence -Phrases @($places['WhereIs'])
    if ($where) {
        $who = @([regex]::Matches($where.Rest, $name) | ForEach-Object { $_.Value })
        if ($who.Count -ne 1) { return $null }
        return [pscustomobject]@{ Kind = 'placequestion'; Ask = 'where'; Name = $who[0] }
    }
    # "qui est au milieu ?"
    $who = Find-LambekPhraseAtStart -Text $Sentence -Phrases @($places['Who'])
    if ($who) {
        $relation = Read-LambekPlaceRelation -Text $who.Rest -Places $places -Name $name
        if (-not $relation) { return $null }
        return [pscustomobject]@{ Kind = 'placequestion'; Ask = 'who'; Relation = $relation }
    }
    if ($Question) { return $null }
    # "Alice, Bob et Chloe sont assis sur un banc"
    $row = [regex]::Match($Sentence, "(?i)$(& $alt $places['Row'])")
    if ($row.Success) {
        $before = $Sentence.Substring(0, $row.Index)
        $and = (@($places['And']) | ForEach-Object { [regex]::Escape($_) }) -join '|'
        $people = @([regex]::Split($before.Trim(), "\s*,\s*|\s+(?:$and)\s+") | Where-Object { $_ })
        if ($people.Count -ge 2 -and @($people | Where-Object { $_ -cnotmatch "^$name$" }).Count -eq 0) { return [pscustomobject]@{ Kind = 'setup'; People = $people } }
        return $null
    }
    # "Alice n'est pas a cote de Bob", "Chloe est juste a gauche d'Alice"
    $first = [regex]::Match($Sentence, "^(?<a>$name)\s+(?<rest>.+)$")
    if (-not $first.Success) { return $null }
    $negated = $false
    $verb = Find-LambekPhraseAtStart -Text $first.Groups['rest'].Value -Phrases @($places['Not'])
    if ($verb) { $negated = $true } else { $verb = Find-LambekPhraseAtStart -Text $first.Groups['rest'].Value -Phrases @($places['Is']) }
    if (-not $verb) { return $null }
    $relation = Read-LambekPlaceRelation -Text $verb.Rest -Places $places -Name $name
    if (-not $relation) { return $null }
    $relation.Negated = $negated
    $relation.A = $first.Groups['a'].Value
    return [pscustomobject]@{ Kind = 'place'; Relation = $relation }
}
