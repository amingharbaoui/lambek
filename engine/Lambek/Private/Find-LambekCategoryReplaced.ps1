function Find-LambekCategoryReplaced {
    param([object] $Premises, [object] $Statements, [object] $Facts)

    # Which older thing told the thing told now replaces: among the sentences that cannot all be true together, the
    # last one told about the same one as the sentence told now. A general rule is never replaced by a sentence about
    # someone, and nothing is replaced when the one told now is about no one in particular
    if (@($Facts).Count -ne 1) { return $null }
    $conflict = @([LambekCategories]::Smallest($Statements, $null))
    if ($conflict.Count -eq 0) { return $null }
    $new = @(for ($i = 0; $i -lt $Premises.Count; $i++) { if ($Premises[$i].Fact -and $Premises[$i].Fact -eq $Facts[0]) { $i } })
    if ($new.Count -ne 1 -or $new[0] -notin $conflict) { return $null }
    # (a general rule is about no one in particular)
    $who = { param($item) $(if ($item.Individual) { "$($item.Individual.Key)" } else { '' }) }
    $about = & $who $Premises[$new[0]].Item
    if (-not $about) { return $null }
    $older = @($conflict | Where-Object { $_ -ne $new[0] -and $Premises[$_].Fact -and (& $who $Premises[$_].Item) -eq $about })
    if ($older.Count -eq 0) { return $null }
    return $older[$older.Count - 1]
}
