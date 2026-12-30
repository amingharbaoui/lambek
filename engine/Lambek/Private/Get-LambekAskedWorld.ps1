function Get-LambekAskedWorld {
    # The world a question is asked of: what Lambek read in Wikidata, and before it what was told, in this conversation
    # and in others. A sentence told is read with the types of the questions ("Zorg wrote Blip" as "who wrote Blip?"):
    # one relation between two names, or the day of one; anything else is left to the readers of what is told
    param([string] $Language)

    $base = Get-LambekFactBase -Language $Language
    if (-not $script:AskedWorld) { $script:AskedWorld = [LambekWorld]::new($base, [string[]] $(if ($base) { $base.Relations() } else { @() })) }
    $world = $script:AskedWorld
    $world.Forget()
    $said = @{}
    $told = @((Get-LambekToldJournal).ToArray()) + @((Get-LambekTold).ToArray())
    foreach ($fact in @($told | Select-Object -Last 200)) {
        if ($fact.PSObject.Properties['Replaced'] -and $fact.Replaced) { continue }
        # (what is wished, denied, said by another or only under a condition is not so)
        if (@('Negated', 'Wish', 'Condition', 'Said' | Where-Object { $fact.PSObject.Properties[$_] -and $fact.$_ }).Count -gt 0) { continue }
        if ($fact.PSObject.Properties['Source'] -and "$($fact.Source)" -eq 'wikidata') { continue }
        $text = "$($fact.Text)"
        if (-not $text -or $text -cnotmatch '\p{Lu}') { continue }
        # (a sentence that says nothing of the world is read once)
        $key = "$($fact.Language)|$text"
        if ($script:WorldUnread.Contains($key)) { continue }
        $read = Read-LambekWorldTold -Text $text -Language "$($fact.Language)" -World $world
        if ($read) { $said[($read -join '|')] = $text } else { [void] $script:WorldUnread.Add($key) }
    }
    return [pscustomobject]@{ World = $world; Said = $said; Day = $(if ($base) { $base.Day } else { '' }) }
}
