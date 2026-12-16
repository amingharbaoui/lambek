function Get-LambekInventoryStarter {
    # The text of a new servers.psd1: what each setting means, and an example to copy, with no server in it yet
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return @'
# The servers Lambek may work on. Add one block per server, save, then press Reload in Connectors.
#
#   Address    host name or IP address of the server
#   Transport  WinRM for a Windows server (JEA endpoint), SSH for a Linux server
#   Port       only when it is not the usual one (WinRM 5985, SSH 22)
#   Groups     names to reach several servers at once, like "on the web servers"
#   Roots      the only folders Lambek may work in on that server
#   Protected  folders inside the roots that are never touched
#   User       (SSH) the Linux user Lambek signs in as, lambek by default
#
# No password here: Windows sign-in for WinRM, an SSH key for Linux.
@{
    # WIN01 = @{
    #     Address   = 'localhost'
    #     Transport = 'WinRM'
    #     Groups    = 'windows', 'lab'
    #     Roots     = 'C:\LambekLab'
    #     Protected = 'C:\LambekLab\keep'
    # }
}
'@
}
