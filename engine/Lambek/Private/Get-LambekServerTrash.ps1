function Get-LambekServerTrash {
    # Lambek's trash on a server, as the inventory says it (the endpoint of the server is set up with the same folder)
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Server
    )

    if ($Server.PSObject.Properties['Trash'] -and $Server.Trash) { return $Server.Trash }
    if ($Server.System -eq 'Windows') { return 'C:\ProgramData\Lambek\trash' }
    return '/var/lib/lambek/trash'
}
