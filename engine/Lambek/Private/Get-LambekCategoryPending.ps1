function Get-LambekCategoryPending {
    # The question Lambek asked in this conversation and waits the answer of (each chat has its own)
    if ($null -eq $script:CategoryPending) { return $null }
    $here = Get-LambekTold
    if ($script:CategoryPending.ContainsKey($here)) { return $script:CategoryPending[$here] }
    return $null
}
