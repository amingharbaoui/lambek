function Get-LambekProblemStore {
    # What was told of a problem in this conversation (each chat has its own), in the order it was told
    if ($null -eq $script:ProblemStores) { $script:ProblemStores = [System.Collections.Generic.Dictionary[object, object]]::new([System.Collections.Generic.ReferenceEqualityComparer]::Instance) }
    $here = Get-LambekTold
    if (-not $script:ProblemStores.ContainsKey($here)) { $script:ProblemStores[$here] = [System.Collections.Generic.List[object]]::new() }
    return , $script:ProblemStores[$here]
}
