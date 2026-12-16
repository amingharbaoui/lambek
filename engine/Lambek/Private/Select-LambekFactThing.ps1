function Select-LambekFactThing {
    # The thing a name names among those of some kinds: the best known, when it is far better known than the next one;
    # a person named by the last word of their name only when that is clear beyond doubt (as the reading of one fact)
    param([object] $Mention, [string[]] $Kinds)

    $things = @($Mention.Things | Where-Object { $thing = $_; @($Kinds | Where-Object { $thing.Is($_) }).Count -gt 0 })
    if ($things.Count -eq 0) { return $null }
    $ratio = $(if ($Mention.Surname) { 3 } else { 2 })
    if ($Mention.Surname -and $things[0].Links -lt 50) { return $null }
    if ($things.Count -gt 1 -and $things[0].Links -lt $ratio * $things[1].Links) { return $null }
    return $things[0]
}
