function Get-LambekCategoryKnown {
    param([string] $Language, [switch] $Shape)

    # What was told, here and before, read as general rules and sentences about someone: each with the thing told it
    # comes from. Only what reads as one counts; rules told with "si" are another kind of thing
    $told = @((Get-LambekTold).ToArray())
    $here = @($told | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
    $before = @((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $here })
    # (a sentence is read with what was told with it, the names and the words said: read again once more is told)
    $context = (@($told | Where-Object { $_.PSObject.Properties['Core'] } | ForEach-Object { "$($_.Core)" }) -join "`n")
    foreach ($fact in @($before) + @($told)) {
        if ($fact.PSObject.Properties['Condition'] -and $fact.Condition) { continue }
        if ($fact.PSObject.Properties['Deduced'] -and $fact.Deduced) { continue }
        if ($fact.PSObject.Properties['Replaced'] -and $fact.Replaced) { continue }
        if ("$($fact.Language)" -ne $Language -or -not $fact.Text) { continue }
        # (one compared with another is no thing one is: "Rex est plus grand que Max" says nothing of "grand")
        if ($fact.PSObject.Properties['Core'] -and "$($fact.Core)".StartsWith('compare(')) { continue }
        $words = "$($fact.Text)"
        if ($fact.PSObject.Properties['Said'] -and $fact.Said) { $words = "$($fact.Said)" }
        $sentence = ((($words.Trim() -replace '[.!;]+\s*$', '') -replace ',', ' ') -replace '\s+', ' ').Trim()
        if (-not (Test-LambekCategoryWording -Text $sentence)) { continue }
        if ($null -eq $script:CategoryReadings) { $script:CategoryReadings = @{} }
        $key = "$Language|$([bool] $Shape)|$sentence|$context"
        if (-not $script:CategoryReadings.ContainsKey($key)) { $script:CategoryReadings[$key] = Read-LambekCategorySentence -Sentence $sentence -Language $Language -Shape:$Shape }
        $read = $script:CategoryReadings[$key]
        if (-not $read -or "$($read.Kind)".StartsWith('ask')) { continue }
        [pscustomobject]@{ Fact = $fact; Item = $read }
    }
}
