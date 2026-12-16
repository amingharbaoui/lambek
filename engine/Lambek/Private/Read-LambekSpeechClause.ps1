function Read-LambekSpeechClause {
    param([string] $Conclusion, [string[]] $Reasons, [switch] $First, [string] $Language)

    # The parts read in the order they are said, each "c'est", "il", "elle" said again as the one named before it
    $listen = (Get-LambekSpeechData -Language $Language)['Listener']
    $genders = (Get-LambekSpeechData -Language $Language)['Gender']
    $order = $(if ($First) { @(, @($Conclusion, $true)) + @($Reasons | ForEach-Object { , @($_, $false) }) } else { @($Reasons | ForEach-Object { , @($_, $false) }) + @(, @($Conclusion, $true)) })
    $named = [System.Collections.Generic.List[object]]::new()
    $gender = @{}
    $items = [System.Collections.Generic.List[object]]::new()
    $clauses = [System.Collections.Generic.List[string]]::new()
    $because = [System.Collections.Generic.List[string]]::new()
    $said = $null
    $saidText = $null
    foreach ($entry in $order) {
        $clause = "$($entry[0])".Trim()
        if (-not $entry[1]) {
            foreach ($that in @($listen['That'])) { if ($clause.StartsWith("$that", [System.StringComparison]::OrdinalIgnoreCase)) { $clause = $clause.Substring("$that".Length); break } }
        }
        foreach ($rule in @($listen['Again'])) {
            if ($clause -notmatch "(?i)$($rule[0])") { continue }
            # (only one named before: anyone else, and it could be either)
            $keys = @($named | ForEach-Object { $_.Key } | Sort-Object -Unique)
            if ($keys.Count -ne 1 -or $keys[0] -eq 'speaker') { return $null }
            $one = @($named)[0]
            if ($rule[2] -and $gender.ContainsKey($one.Key) -and $gender[$one.Key] -ne $rule[2]) { return $null }
            $clause = [regex]::Replace($clause, "(?i)$($rule[0])", "$($rule[1])".Replace('{n}', $one.Written.Replace('$', '$$')))
            break
        }
        $plain = ConvertTo-LambekSpeechPlain -Text $clause
        $known = "$Language|$([bool] $entry[1])|$plain"
        if ($null -eq $script:SpeechReadings) { $script:SpeechReadings = @{} }
        if (-not $script:SpeechReadings.ContainsKey($known)) { $script:SpeechReadings[$known] = Read-LambekCategorySentence -Sentence $plain -Language $Language -Listener -Strict:$entry[1] }
        $item = $script:SpeechReadings[$known]
        if (-not $item -or "$($item.Kind)".StartsWith('ask')) { return $null }
        if ($item.Individual) {
            $named.Add($item.Individual)
            if ($item.Kind -eq 'is') { foreach ($rule in @($genders)) { if ("$($item.Written.Predicate)" -match "$($rule[0])") { $gender[$item.Individual.Key] = "$($rule[1])" } } }
        }
        $clauses.Add($clause)
        if ($entry[1]) { $said = $item; $saidText = $clause } else { $items.Add($item); $because.Add($clause) }
    }
    $key = "$(Get-LambekCategorySignature -Item $said)`n$((@($items | ForEach-Object { Get-LambekCategorySignature -Item $_ } | Sort-Object) -join "`n"))"
    return [pscustomobject]@{ Key = $key; Conclusion = $said; Items = $items.ToArray(); Clauses = $clauses.ToArray(); Said = $saidText; Because = $because.ToArray() }
}
