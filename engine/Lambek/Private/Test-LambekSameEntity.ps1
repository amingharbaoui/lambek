function Test-LambekSameEntity {
    param([pscustomobject] $Before, [pscustomobject] $After)

    # Every value found before is still there, unchanged (a correction may only add a place)
    $left = [System.Collections.Generic.List[string]]::new()
    foreach ($entity in $After.Entities) { $left.Add("$($entity.Type)|$(Format-LambekValue -Value $entity.Value)") }
    foreach ($entity in $Before.Entities) {
        if (-not $left.Remove("$($entity.Type)|$(Format-LambekValue -Value $entity.Value)")) { return $false }
    }
    return $true
}
