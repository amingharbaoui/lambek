function Test-LambekWorldTold {
    # Whether the user said something of that name (in this conversation or another): what they said is answered
    # from what they said, never from Wikidata ("Paul est le frere de Julie", then "qui est le frere de Julie ?")
    param([string] $Name)
    $plain = " $([LambekFacts]::Plain($Name)) "
    if ($plain.Trim().Length -eq 0) { return $false }
    $told = @((Get-LambekTold).ToArray()) + @((Get-LambekToldJournal).ToArray())
    foreach ($entry in $told) {
        $text = $(if ($entry -is [System.Collections.IDictionary]) { $entry['Text'] } elseif ($entry.PSObject.Properties['Text']) { $entry.Text } else { $null })
        if ($text -and " $([LambekFacts]::Plain("$text")) ".Contains($plain)) { return $true }
    }
    return $false
}
