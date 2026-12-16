function Add-LambekBoardFact {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Fact,

        [string] $Status = 'told',

        [string] $Source = 'user'
    )

    # A thing told, put on the board: what it says (its key, the same whatever the order of its parts), its sign,
    # what it is the reason of, the way it was written, the day it was told
    $core = $null
    if ($Fact.PSObject.Properties['Core'] -and $Fact.Core) { $core = "$($Fact.Core)" }
    $reasonFor = $null
    if ($Fact.PSObject.Properties['ReasonFor'] -and $Fact.ReasonFor) { $reasonFor = "$($Fact.ReasonFor)" }
    $negated = [bool] ($Fact.PSObject.Properties['Negated'] -and $Fact.Negated)
    $day = $null
    if ($Fact.PSObject.Properties['Told'] -and $Fact.Told) { $day = "$($Fact.Told)" }
    return (Get-LambekBoard).Put($Fact, $Status, $Source, $day, $core, $negated, $reasonFor, "$($Fact.Form)", [int[]] @())
}
