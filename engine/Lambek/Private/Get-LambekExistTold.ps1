function Get-LambekExistTold {
    param([string] $Thing, [string] $Language)

    # The things told of how many there are of a thing, the last first: those whose thing has the same lemma
    $dictionary = Get-LambekDictionary -Language $Language
    $lemmas = {
        param([string] $word)
        $plain = ConvertTo-LambekNormalizedText -Text $word
        $set = [System.Collections.Generic.HashSet[string]]::new()
        [void] $set.Add($plain)
        if ($dictionary) { foreach ($lemma in @($dictionary.Lemmas($plain, $Language) | Where-Object { $_.Pos -eq 'n' })) { [void] $set.Add((ConvertTo-LambekNormalizedText -Text "$($lemma.Lemma)")) } }
        return , $set
    }
    $wanted = & $lemmas (@($Thing -split '\s+')[0])
    $told = @((Get-LambekTold).ToArray())
    $here = @($told | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
    $before = @((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $here })
    $found = @(foreach ($fact in @($before) + @($told)) {
            if (-not $fact -or "$($fact.Action)" -ne 'verb:exist' -or "$($fact.Language)" -ne $Language) { continue }
            if ($fact.PSObject.Properties['Replaced'] -and $fact.Replaced) { continue }
            $thing = "$(Get-LambekExistValue -Fact $fact -Name 'thing')"
            if (-not (& $lemmas (@($thing -split '\s+')[0])).Overlaps($wanted)) { continue }
            $fact
        })
    [array]::Reverse($found)
    return $found
}
