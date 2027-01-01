function Test-LambekWorldOnline {
    # Whether Lambek may ask Wikidata itself what its own slice does not hold: by itself, unless the user turned it off
    # (the switch in the settings of the app), never when LAMBEK_OFFLINE is set, nor during a bench (only the answers
    # kept in the bench's frozen cache are read then)
    if ($env:LAMBEK_OFFLINE) { return $false }
    if ($script:WorldCache) { return $false }
    return (Get-LambekSetting -Name 'Online' -Default $true) -eq $true
}
