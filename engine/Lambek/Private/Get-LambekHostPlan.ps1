function Get-LambekHostPlan {
    param(
        [hashtable] $State,
        [hashtable] $Params
    )

    if (-not $Params.ContainsKey('id') -or -not $State.Plans.Contains($Params.id)) {
        throw 'Unknown plan id. Ask again.'
    }
    return $State.Plans[$Params.id]
}
