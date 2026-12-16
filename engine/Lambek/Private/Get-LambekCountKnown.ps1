function Get-LambekCountKnown {
    param([string] $Language)

    # What was told of how many, in the language: each thing told read again with how many (its own words)
    $told = @((Get-LambekTold).ToArray())
    $here = @($told | Where-Object { $_.PSObject.Properties['Hash'] -and $_.Hash } | ForEach-Object { $_.Hash })
    $before = @((Get-LambekToldJournal).ToArray() | Where-Object { $_.Hash -notin $here })
    foreach ($fact in @($before) + @($told)) {
        if (-not $fact -or "$($fact.Language)" -ne $Language -or -not $fact.Text) { continue }
        if ($fact.PSObject.Properties['Replaced'] -and $fact.Replaced) { continue }
        $core = $(if ($fact.PSObject.Properties['Core']) { "$($fact.Core)" } else { '' })
        if ($core -and -not ($core.StartsWith('count(') -or $core.StartsWith('category(some|'))) { continue }
        $item = Read-LambekCategoryTagged -Sentence (("$($fact.Text)".Trim()) -replace '[.!;]+\s*$', '') -Language $Language -Counting
        if (-not $item -or -not $item.PSObject.Properties['Count'] -or $item.Kind -notin 'some', 'count') { continue }
        [pscustomobject]@{ Fact = $fact; Item = $item }
    }
}
