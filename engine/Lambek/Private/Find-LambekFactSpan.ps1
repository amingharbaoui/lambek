function Find-LambekFactSpan {
    # Where one of the phrases is among the words, from a place on: the first place, the longest phrase there
    # (Before: the places a phrase may start at end there; To: where every phrase must end)
    param([string[]] $Words, [object[]] $Phrases, [int] $From = 0, [int] $To = -1, [int] $Before = -1)

    if ($To -lt 0) { $To = $Words.Count }
    if ($Before -lt 0) { $Before = $To }
    # (the phrases as words said with spaces: a phrase given as its words is said with them)
    $said = [string[]] @(foreach ($phrase in $Phrases) { if ($phrase) { "$phrase" } })
    return [LambekFacts]::Spans($Words, $said, $From, $To, $Before)
}
