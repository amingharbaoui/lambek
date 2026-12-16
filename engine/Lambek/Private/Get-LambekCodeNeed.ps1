function Get-LambekCodeNeed {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Model
    )

    # Which parts of the program the steps use, so a program only holds the functions it calls
    $operations = @($Model.Steps | ForEach-Object { $_.Operation })
    $need = @{
        List   = $operations -contains 'list'
        Delete = $operations -contains 'delete'
        Copy   = $operations -contains 'copy'
        Move   = $operations -contains 'move'
        Rename = $operations -contains 'rename'
        Create = $operations -contains 'create'
    }
    $need.Transfer = $need.Copy -or $need.Move
    $need.Select = $need.List -or $need.Delete -or $need.Transfer
    $need.Changes = $need.Delete -or $need.Transfer -or $need.Rename -or $need.Create
    return $need
}
