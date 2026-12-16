function Read-LambekFactName {
    # A thing of some kinds named at a place of the question: by its name ("Germinal", "la Joconde", "du film Titanic"),
    # or by what it is ("du pays le plus peuple d'Europe"); with where its name ends
    param([string[]] $Words, [int] $At, [string[]] $Kinds, [string] $Language, [hashtable] $Facts, [int] $Depth)

    if ($At -ge $Words.Count) { return $null }
    if ($Depth -lt 2) {
        $inner = Read-LambekFactNoun -Words $Words -At $At -Language $Language -Facts $Facts -Depth ($Depth + 1)
        if ($inner -and @($Kinds | Where-Object { $inner.Thing.Is($_) }).Count -gt 0) { return $inner }
    }
    $base = Get-LambekFactBase
    $mentions = @($base.Find(($Words -join ' ')))
    $nouns = @($Kinds | ForEach-Object { @($Facts['Kinds'][$_]) })
    # (a small word or the kind of the thing before its name: "de la Joconde", "du film Titanic")
    $places = [System.Collections.Generic.List[int]]::new()
    $places.Add($At)
    $at = $At
    if ($Words[$at] -in @($Facts['Query']['Determiners'])) { $at++; $places.Add($at) }
    $noun = @(Find-LambekFactSpan -Words $Words -Phrases $nouns -From $at -Before ($at + 1))
    if ($noun.Count -gt 0) { $places.Add($at + $noun[0].Length) }
    foreach ($place in $places) {
        $here = @($mentions | Where-Object Start -EQ $place | Sort-Object Length -Descending)
        foreach ($mention in $here) {
            $thing = Select-LambekFactThing -Mention $mention -Kinds $Kinds
            if ($thing) { return [pscustomobject]@{ Thing = $thing; Start = $place; End = $place + $mention.Length; Lines = @(); Fact = $null } }
            # (the longest name at that place only: "Les Miserables" is not "Les")
            break
        }
    }
    return $null
}
