function Get-LambekLastProof {
    # What the last answer of this conversation rested on, for "pourquoi ?" (each chat has its own conversation)
    if ($null -eq $script:LastProofs) { $script:LastProofs = [System.Collections.Generic.Dictionary[object, object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance) }
    $here = Get-LambekTold
    if ($script:LastProofs.ContainsKey($here)) { return $script:LastProofs[$here] }
    return $null
}
