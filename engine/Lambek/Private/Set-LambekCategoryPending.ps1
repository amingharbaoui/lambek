function Set-LambekCategoryPending {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Keeps a value in memory only.')]
    param([pscustomobject] $Pending)

    if ($null -eq $script:CategoryPending) { $script:CategoryPending = [System.Collections.Generic.Dictionary[object, object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance) }
    $here = Get-LambekTold
    if ($Pending) { $script:CategoryPending[$here] = $Pending } else { [void] $script:CategoryPending.Remove($here) }
}
