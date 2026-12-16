function Get-LambekDerivationFallen {
    param(
        [object[]] $Gone,
        [object] $Statements,
        [hashtable] $Atoms,
        [string[]] $Keys,
        # (what is told now and not kept yet, for a conclusion worked out again by its own part: Get-LambekDerivationVerdict)
        [object[]] $Extra
    )

    # The conclusions of this conversation that rested on a thing taken back and no longer follow from what is still told
    # (each worked out again: one that still holds by something else stays). They are forgotten as concluded; each says
    # whether what is told now says the contrary of it (Opposite)
    if ($null -eq $script:Derivations -or @($Gone).Count -eq 0) { return @() }
    $here = Get-LambekTold
    if (-not $script:Derivations.ContainsKey($here)) { return @() }
    $list = $script:Derivations[$here]
    $same = {
        param($a, $b)
        if ([object]::ReferenceEquals($a, $b)) { return $true }
        $hashA = $(if ($a.PSObject.Properties['Hash'] -and $a.Hash) { "$($a.Hash)" } else { '' })
        $hashB = $(if ($b.PSObject.Properties['Hash'] -and $b.Hash) { "$($b.Hash)" } else { '' })
        if ($hashA -and $hashB) { return $hashA -eq $hashB }
        return "$($a.Text)" -eq "$($b.Text)" -and "$($a.Told)" -eq "$($b.Told)"
    }
    $fallen = [System.Collections.Generic.List[object]]::new()
    for ($i = $list.Count - 1; $i -ge 0; $i--) {
        $derivation = $list[$i]
        $rested = @($derivation.Facts | Where-Object { $fact = $_; @($Gone | Where-Object { & $same $fact $_ }).Count -gt 0 })
        if ($rested.Count -eq 0) { continue }
        $opposite = $false
        if ($derivation.PSObject.Properties['Check'] -and $derivation.Check) {
            # (a comparison or a belief: worked out again by its own part; what now says both still says it)
            $now = Get-LambekDerivationVerdict -Derivation $derivation -Extra $Extra
            $still = $now -in $derivation.Verdict, 'both'
            $opposite = $now -in 'true', 'false' -and $now -ne $derivation.Verdict
        }
        else {
            $individual = $(if ($derivation.Item.Individual) { "$($derivation.Item.Individual.Key)" } else { '' })
            $still = $null
            # (none given: what is taken back is no thing one is, which a conclusion of the categories rested on)
            if ($null -eq $Statements) { $still = $true }
            elseif ([LambekCategories]::Satisfiable($Statements)) {
                $still = [LambekCategories]::Shortest($Statements, (Get-LambekCategoryOpposite -Item $derivation.Item -Atoms $Atoms -Individual $individual -No:($derivation.Verdict -eq 'false')), $Keys, [LambekCategories]::DefaultBudget)
                if (-not $still) { $opposite = [bool] [LambekCategories]::Shortest($Statements, (Get-LambekCategoryOpposite -Item $derivation.Item -Atoms $Atoms -Individual $individual -No:($derivation.Verdict -ne 'false')), $Keys, [LambekCategories]::DefaultBudget) }
            }
        }
        if (-not $still) {
            $derivation.Opposite = $opposite
            # (one said as the very thing taken back, "Max est plus grand que Tom" for "Tom n'est pas plus grand que
            # Max": no longer held, and not said again)
            $plain = ConvertTo-LambekNormalizedText -Text "$($derivation.Sentence)"
            $derivation | Add-Member -NotePropertyName Same -NotePropertyValue (@($Gone | Where-Object { $_.PSObject.Properties['Text'] -and (ConvertTo-LambekNormalizedText -Text "$($_.Text)") -eq $plain }).Count -gt 0) -Force
            $fallen.Insert(0, $derivation)
            $list.RemoveAt($i)
        }
    }
    return @($fallen)
}
