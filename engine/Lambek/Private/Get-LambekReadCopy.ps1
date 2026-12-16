function Get-LambekReadCopy {
    # A reading kept for this message, as a copy its caller may add to (Corrections, Grammar); nothing when not kept
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Key
    )

    $kept = $null
    if (-not $script:ReadCache.TryGetValue($Key, [ref] $kept)) { return $null }
    return $kept.PSObject.Copy()
}
