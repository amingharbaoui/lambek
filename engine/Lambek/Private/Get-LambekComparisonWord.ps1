function Get-LambekComparisonWord {
    param([string] $Language)

    # The words of a language that say more, less and than (Dialogue.General.Comparing), and the two that say as much
    # ("aussi ... que", "as ... as": As and Like), and the adjectives said in their comparative by themselves, which
    # the treebanks do not mark so ("maior", "meilleur": Comparatives); nothing when it has none
    if ($null -eq $script:ComparisonWords) { $script:ComparisonWords = @{} }
    if ($script:ComparisonWords.ContainsKey($Language)) { return $script:ComparisonWords[$Language] }
    $script:ComparisonWords[$Language] = $null
    $dialogue = (Get-LambekLexicon -Language $Language).Dialogue
    $general = $(if ($dialogue -and $dialogue['General']) { $dialogue['General'] } else { $null })
    if (-not $general -or -not $general.Contains('Comparing')) { return $null }
    $words = $general['Comparing']
    if (-not $words -or -not $words['Than'] -or @($words['Than']).Count -eq 0) { return $null }
    $plain = { param($list) @(@($list) | Where-Object { $_ } | ForEach-Object { ConvertTo-LambekNormalizedText -Text "$_" }) }
    $get = { param($key) $(if ($words.Contains($key)) { & $plain $words[$key] } else { @() }) }
    $script:ComparisonWords[$Language] = [pscustomobject]@{ More = (& $plain $words['More']); Less = (& $plain $words['Less']); Than = (& $plain $words['Than']); As = @(& $get 'As'); Like = @(& $get 'Like'); Comparatives = @(& $get 'Comparatives') }
    return $script:ComparisonWords[$Language]
}
