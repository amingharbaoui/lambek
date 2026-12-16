function Get-LambekExistValue {
    param([pscustomobject] $Fact, [string] $Name)

    # A value of a thing told of how many there are, told here (Parameters) or before, read back from the journal
    # (Values)
    if ($Fact.PSObject.Properties['Values'] -and $Fact.Values) { return "$($Fact.Values[$Name])" }
    if ($Fact.PSObject.Properties['Parameters'] -and $Fact.Parameters) { return "$($Fact.Parameters[$Name])" }
    return ''
}
