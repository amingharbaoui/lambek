function Get-LambekVerbRisk {
    param([string] $Word, [object] $Lexicon)

    # The highest risk of the actions a verb names (itself or its base form); a verb of no action counts as high
    $names = @($Word)
    if ($Lexicon.BaseForms.ContainsKey($Word)) { $names += $Lexicon.BaseForms[$Word] }
    $order = @{ low = 0; medium = 1; high = 2 }
    $risk = $null
    foreach ($pack in $script:Packs.Values) {
        foreach ($action in $pack.Actions) {
            if (@($action.Verbs | Where-Object { $_ -in $names }).Count -eq 0) { continue }
            if ($null -eq $risk -or $order[$action.Risk] -gt $order[$risk]) { $risk = $action.Risk }
        }
    }
    if ($null -eq $risk) { return 'high' }
    return $risk
}
