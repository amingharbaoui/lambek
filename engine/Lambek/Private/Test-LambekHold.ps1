function Test-LambekHold {
    param([pscustomobject] $Fact, [pscustomobject] $Condition)

    # A thing held says what the condition says: the same verb, the same one, the same complements in any order,
    # the same sign; and the same day when the condition names one
    if ($Fact.PSObject.Properties['Condition'] -and $Fact.Condition) { return $false }
    if (-not $Fact.PSObject.Properties['Core'] -or -not $Fact.Core -or -not $Condition.PSObject.Properties['Core'] -or -not $Condition.Core) { return $false }
    if ([bool] ($Fact.PSObject.Properties['Negated'] -and $Fact.Negated) -ne [bool] ($Condition.PSObject.Properties['Negated'] -and $Condition.Negated)) { return $false }
    $plain = { param($core) ConvertTo-LambekNormalizedText -Text ([LambekBoard]::Canonical((Get-LambekCoreTermOf -Core "$core"))) }
    if ((& $plain $Fact.Core) -cne (& $plain $Condition.Core)) { return $false }
    $day = Get-LambekCoreDayOf -Core "$($Condition.Core)"
    return (-not $day -or $day -eq (Get-LambekCoreDayOf -Core "$($Fact.Core)"))
}
