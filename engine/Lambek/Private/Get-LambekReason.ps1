function Get-LambekReason {
    param([pscustomobject] $Fact, [object[]] $Facts)

    # The things told as the reason of this one ("...because she works in Lyon"), once each
    if (-not $Fact.PSObject.Properties['Core'] -or -not $Fact.Core) { return @() }
    return @((Get-LambekBoard).Reasons("$($Fact.Core)", [object[]] @($Facts)))
}
