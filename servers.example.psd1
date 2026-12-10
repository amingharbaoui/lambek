# The server inventory of the test lab: copy it to servers.psd1 in the Lambek data folder
# (%LOCALAPPDATA%\Lambek on Windows) and change it to your own servers.
#
#   Address    host name or IP address of the server
#   Transport  WinRM for a Windows server (JEA endpoint), SSH for a Linux server (fixed endpoint)
#   Port       only when it is not the usual one (WinRM 5985, SSH 22)
#   Groups     names to reach several servers at once, like "on the web servers"
#   Roots      the only folders Lambek may work in on that server
#   Protected  folders inside the roots that are never touched
#   Trash      where a deletion that can be undone puts the files (by default C:\ProgramData\Lambek\trash,
#              /var/lib/lambek/trash)
#   User       (SSH) the Linux user Lambek signs in as, lambek by default
#   Elevated   (SSH) $true when the endpoint may run as root through sudo, for tasks that need it
#
# No password here: Windows sign-in for WinRM, an SSH key for Linux.
@{
    # This Windows PC, through WinRM to itself
    WIN01 = @{
        Address   = 'localhost'
        Transport = 'WinRM'
        Groups    = 'windows', 'lab'
        Roots     = 'C:\LambekLab'
        Protected = 'C:\LambekLab\keep'
    }

    # Kali in WSL2 on the same PC, its SSH server on port 2222 (port 22 may already be taken on Windows)
    LNX01 = @{
        Address   = 'localhost'
        Port      = 2222
        Transport = 'SSH'
        User      = 'lambek'
        Groups    = 'linux', 'lab'
        Roots     = '/srv/lambek-lab'
        Protected = '/srv/lambek-lab/keep'
    }
}
