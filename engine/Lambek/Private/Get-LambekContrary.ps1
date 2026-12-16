function Get-LambekContrary {
    param([pscustomobject] $Fact, [object[]] $Facts)

    # The things told that say the opposite: the same verb, the same one, the same complements in any order, the same day,
    # but one says "not". Both are kept, and both are said (four-valued logic of Belnap: a contradiction stays local).
    # A thing of this conversation is also in the journal: it is said once
    if (-not $Fact.PSObject.Properties['Core'] -or -not $Fact.Core) { return @() }
    $mine = [bool] ($Fact.PSObject.Properties['Negated'] -and $Fact.Negated)
    return @((Get-LambekBoard).Contraries($Fact, "$($Fact.Core)", $mine, [object[]] @($Facts)))
}
