function Join-LambekPackGloss {
    # A word one pack says in English is the same word for every pack: "escribir" is "write" in the code pack, so the
    # files pack, which knows "write" ("write a file"), knows "escribir" too, with the types it gives "write" and as a
    # verb of the actions "write" is a verb of. Only what the packs themselves say is joined (their Gloss), in every
    # language but English, and nothing a pack says of a word in a language is changed: a word is added where it has none.
    # Run again each time a pack is registered; what was joined before is taken back first, so a pack read again
    # leaves nothing behind.
    [CmdletBinding()]
    param()

    # What was joined before
    foreach ($pack in $script:Packs.Values) {
        if (-not $pack.PSObject.Properties['Joined']) { $pack | Add-Member -NotePropertyName Joined -NotePropertyValue @{ Words = @(); Verbs = @(); Languages = @() } }
        foreach ($entry in @($pack.Joined.Words)) {
            if ($pack.Words.ContainsKey($entry.Language)) { [void] $pack.Words[$entry.Language].Remove($entry.Word) }
            if ($entry.Glossed -and $pack.Gloss -and $pack.Gloss.ContainsKey($entry.Language)) { [void] $pack.Gloss[$entry.Language].Remove($entry.Word) }
        }
        foreach ($entry in @($pack.Joined.Verbs)) { $entry.Action['Verbs'] = @($entry.Action['Verbs'] | Where-Object { $_ -ne $entry.Word }) }
        foreach ($language in @($pack.Joined.Languages)) { if ($pack.Words.ContainsKey($language) -and $pack.Words[$language].Count -eq 0) { [void] $pack.Words.Remove($language) } }
        $pack.Joined = @{ Words = @(); Verbs = @(); Languages = @() }
    }

    # Every word of a language said in English by any pack ("escribir": "write")
    $said = @{}
    foreach ($pack in $script:Packs.Values) {
        if (-not $pack.Gloss) { continue }
        foreach ($language in $pack.Gloss.Keys) {
            if ($language -eq 'en') { continue }
            if (-not $said.ContainsKey($language)) { $said[$language] = @{} }
            foreach ($entry in $pack.Gloss[$language].GetEnumerator()) {
                if (-not $said[$language].ContainsKey($entry.Key)) { $said[$language][$entry.Key] = [System.Collections.Generic.HashSet[string]]::new() }
                [void] $said[$language][$entry.Key].Add([string] $entry.Value)
            }
        }
    }

    # Given to each pack that knows the English word and has nothing for that word in that language
    foreach ($pack in $script:Packs.Values) {
        if (-not $pack.Words -or -not $pack.Words.ContainsKey('en')) { continue }
        $english = $pack.Words['en']
        foreach ($language in $said.Keys) {
            foreach ($word in @($said[$language].Keys | Sort-Object)) {
                foreach ($meaning in @($said[$language][$word] | Sort-Object)) {
                    if (-not $english.ContainsKey($meaning)) { continue }
                    # (a language the pack had no word of: it still does not speak it, Get-LambekCategory does not offer it there)
                    if (-not $pack.Words.ContainsKey($language)) { $pack.Words[$language] = @{}; $pack.Joined.Languages += $language }
                    if ($pack.Words[$language].ContainsKey($word)) { continue }
                    $pack.Words[$language][$word] = @($english[$meaning])
                    $glossed = $false
                    if ($pack.Gloss) {
                        if (-not $pack.Gloss.ContainsKey($language)) { $pack.Gloss[$language] = @{} }
                        if (-not $pack.Gloss[$language].ContainsKey($word)) { $pack.Gloss[$language][$word] = $meaning; $glossed = $true }
                    }
                    $pack.Joined.Words += @{ Language = $language; Word = $word; Glossed = $glossed }
                    foreach ($action in @($pack.Actions)) {
                        if ($meaning -in @($action['Verbs']) -and $word -notin @($action['Verbs'])) {
                            $action['Verbs'] = @(@($action['Verbs']) + $word)
                            $pack.Joined.Verbs += @{ Action = $action; Word = $word }
                        }
                    }
                }
            }
        }
    }
}
