function Get-LambekAccess {
    <#
    .SYNOPSIS
        The folders of this computer you let Lambek work in, with the day each one was given.
    .EXAMPLE
        Get-LambekAccess
    #>
    [CmdletBinding()]
    param()

    Get-LambekAccessFolder
}
