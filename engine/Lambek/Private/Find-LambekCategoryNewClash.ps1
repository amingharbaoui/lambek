function Find-LambekCategoryNewClash {
    param([System.Collections.Generic.List[object]] $Premises, [object[]] $Now)

    # The fewest premises that cannot be true together and hold something told now (Now: the things told now), as
    # indices of the premises; none when what is told now can be true with the rest. What already could not be true
    # was said when it was told: it is set aside, so what cannot be true with what is told now is found under it
    $toldNow = @($Now)
    $keep = [System.Collections.Generic.List[int]]::new()
    for ($i = 0; $i -lt $Premises.Count; $i++) { $keep.Add($i) }
    $isNow = { param($premise) $premise.Fact -and @($toldNow | Where-Object { [object]::ReferenceEquals($_, $premise.Fact) }).Count -gt 0 }
    while ($true) {
        $atoms = @{}
        $statements = [LambekCategoryStatement[]] @($keep | ForEach-Object { ConvertTo-LambekCategoryStatement -Item $Premises[$_].Item -Atoms $atoms })
        if ([LambekCategories]::Satisfiable($statements)) { return @() }
        $core = @([LambekCategories]::Smallest($statements, $null) | ForEach-Object { $keep[$_] })
        if (@($core | Where-Object { & $isNow $Premises[$_] }).Count -gt 0) { return $core }
        $before = @($core | Where-Object { $Premises[$_].Fact })
        if ($before.Count -eq 0) { return @() }
        foreach ($i in $before) { [void] $keep.Remove($i) }
    }
}
