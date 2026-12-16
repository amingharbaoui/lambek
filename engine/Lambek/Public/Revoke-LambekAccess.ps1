function Revoke-LambekAccess {
    <#
    .SYNOPSIS
        Takes back the access to a folder given with Grant-LambekAccess: Lambek asks again before working there.
    .EXAMPLE
        Revoke-LambekAccess -Path $HOME\Documents
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [string] $Path
    )

    $folders = @(Get-LambekAccessFolder)
    $gone = @($folders | Where-Object { $_.Path.Replace('/', '\').TrimEnd('\') -eq $Path.Replace('/', '\').TrimEnd('\') -or $_.Path -eq $Path })
    if ($gone.Count -eq 0) { throw "Lambek has no access to '$Path' to take back. The folders it may work in: Get-LambekAccess." }
    if ($PSCmdlet.ShouldProcess($Path, 'Take back the access of Lambek to this folder')) {
        Save-LambekAccessFolder -Folders @($folders | Where-Object { $_ -notin $gone })
        Write-LambekAudit -Path $script:AuditPath -EventName 'Revoked' -Detail $gone[0].Path
    }
}
