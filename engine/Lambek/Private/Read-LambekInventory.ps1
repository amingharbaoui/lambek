function Read-LambekInventory {
    <#
    .SYNOPSIS
        Reads the server inventory (servers.psd1) and checks every server in it.
    .DESCRIPTION
        The inventory is a PowerShell data file: one entry per server, with its address, its transport and the only
        folders Lambek may work in there. Import-PowerShellDataFile reads it as data and never runs code from it.
        Every problem in the file is gathered and reported at once, each with the server it belongs to, so that one
        run of Lambek is enough to see everything to fix. No file means no servers: Lambek works on this machine only.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @() }

    try {
        $data = Import-PowerShellDataFile -LiteralPath $Path
    }
    catch {
        throw "The server inventory could not be read ($Path): $($_.Exception.Message)"
    }

    $problems = [System.Collections.Generic.List[string]]::new()
    $servers = [System.Collections.Generic.List[object]]::new()
    $known = 'Address', 'Transport', 'Port', 'Groups', 'Roots', 'Protected', 'Trash', 'User', 'Elevated'

    foreach ($name in @($data.Keys | Sort-Object)) {
        $entry = $data[$name]
        # A name as Windows and DNS accept it for a machine: a letter, then letters, digits or dashes, 15 at most
        if ($name -notmatch '^[A-Za-z][A-Za-z0-9-]{0,14}$') {
            $problems.Add("${name}: a server name starts with a letter and has at most 15 letters, digits or dashes.")
            continue
        }
        if ($entry -isnot [hashtable]) {
            $problems.Add("${name}: its settings must be written as @{ ... }.")
            continue
        }

        # Every key must be a known one: a typo ("Root" for "Roots") would otherwise be silently ignored
        foreach ($key in $entry.Keys) {
            if ($key -in 'Password', 'Credential', 'Secret', 'Key') {
                $problems.Add("${name}: no '$key' in the inventory; Lambek uses Windows sign-in or an SSH key, never a password in a file.")
            }
            elseif ($key -notin $known) {
                $problems.Add("${name}: unknown setting '$key' (known: $($known -join ', ')).")
            }
        }

        $transport = [string] $entry['Transport']
        if ($transport -notin 'WinRM', 'SSH') {
            $problems.Add("${name}: Transport must be WinRM (Windows) or SSH (Linux), not '$transport'.")
            continue
        }
        # Written as WinRM and SSH, whatever case the file uses
        $transport = @('WinRM', 'SSH') | Where-Object { $_ -eq $transport }
        $windows = $transport -eq 'WinRM'

        $address = [string] $entry['Address']
        if ([string]::IsNullOrWhiteSpace($address) -or $address -match '\s') {
            $problems.Add("${name}: Address must be a host name or an IP address, without spaces.")
        }

        # The port of the transport unless the file says otherwise
        $port = 5985
        if (-not $windows) { $port = 22 }
        if ($entry.ContainsKey('Port')) {
            $number = 0
            if (-not [int]::TryParse([string] $entry['Port'], [ref] $number) -or $number -lt 1 -or $number -gt 65535) {
                $problems.Add("${name}: Port must be a number from 1 to 65535.")
            }
            else { $port = $number }
        }

        $groups = @($entry['Groups'] | Where-Object { $null -ne $_ } | ForEach-Object { [string] $_ })
        foreach ($group in $groups) {
            if ($group -notmatch '^[A-Za-z][A-Za-z0-9-]{0,30}$') {
                $problems.Add("${name}: the group '$group' must start with a letter and have only letters, digits or dashes.")
            }
        }

        # The folders Lambek may work in on that server, written the way that server writes them
        $roots = @($entry['Roots'] | Where-Object { $null -ne $_ } | ForEach-Object { ([string] $_).TrimEnd('\', '/') })
        if ($roots.Count -eq 0) {
            $problems.Add("${name}: Roots must name at least one folder Lambek may work in.")
        }
        foreach ($root in $roots) {
            $problem = Test-LambekServerFolder -Path $root -Windows:$windows
            if ($problem) { $problems.Add("${name}: Roots '$root' $problem") }
        }

        # Folders never touched, each inside one of the roots
        $protected = @($entry['Protected'] | Where-Object { $null -ne $_ } | ForEach-Object { ([string] $_).TrimEnd('\', '/') })
        foreach ($folder in $protected) {
            $problem = Test-LambekServerFolder -Path $folder -Windows:$windows
            if ($problem) { $problems.Add("${name}: Protected '$folder' $problem") }
            elseif (-not ($roots | Where-Object { Test-LambekInsideFolder -Path $folder -Folder $_ -Windows:$windows })) {
                $problems.Add("${name}: Protected '$folder' is not inside one of its Roots.")
            }
        }

        # Lambek's trash on that server, where a deletion that can be undone puts the files
        $trash = $(if ($windows) { 'C:\ProgramData\Lambek\trash' } else { '/var/lib/lambek/trash' })
        if ($entry.ContainsKey('Trash')) {
            $trash = ([string] $entry['Trash']).TrimEnd('\', '/')
            $problem = Test-LambekServerFolder -Path $trash -Windows:$windows
            if ($problem) { $problems.Add("${name}: Trash '$trash' $problem") }
        }

        # The Linux user Lambek signs in as, and whether its endpoint may run as root through sudo
        $user = $null
        $elevated = $false
        if ($windows) {
            foreach ($key in 'User', 'Elevated') {
                if ($entry.ContainsKey($key)) { $problems.Add("${name}: $key is only for SSH servers; on Windows the JEA endpoint decides.") }
            }
        }
        else {
            $user = 'lambek'
            if ($entry.ContainsKey('User')) { $user = [string] $entry['User'] }
            if ($user -cnotmatch '^[a-z_][a-z0-9_-]{0,31}$') {
                $problems.Add("${name}: User '$user' is not a valid Linux user name.")
            }
            if ($entry.ContainsKey('Elevated')) {
                if ($entry['Elevated'] -isnot [bool]) { $problems.Add("${name}: Elevated must be `$true or `$false.") }
                else { $elevated = $entry['Elevated'] }
            }
        }

        $servers.Add([pscustomobject]@{
                PSTypeName = 'Lambek.Server'
                Name       = $name.ToUpperInvariant()
                Address    = $address
                Port       = $port
                Transport  = $transport
                System     = if ($windows) { 'Windows' } else { 'Linux' }
                User       = $user
                Elevated   = $elevated
                Groups     = $groups
                Roots      = $roots
                Protected  = $protected
                Trash      = $trash
            })
    }

    # Two names for the same endpoint would run the same plan twice on one machine
    foreach ($same in $servers | Group-Object -Property { "$($_.Transport)|$($_.Address.ToLowerInvariant())|$($_.Port)" } | Where-Object Count -gt 1) {
        $names = ($same.Group.Name | Sort-Object) -join ', '
        $problems.Add("${names}: the same address, port and transport; one machine must have one name.")
    }
    # A group with the name of a server would make "on X" mean two things
    foreach ($server in $servers) {
        foreach ($group in $server.Groups) {
            if ($servers.Name -contains $group.ToUpperInvariant()) {
                $problems.Add("$($server.Name): the group '$group' has the name of a server.")
            }
        }
    }

    if ($problems.Count -gt 0) {
        $count = if ($problems.Count -eq 1) { '1 problem' } else { "$($problems.Count) problems" }
        throw "The server inventory has $count ($Path):`n- $($problems -join "`n- ")"
    }
    return $servers.ToArray()
}

function Test-LambekServerFolder {
    # Why a folder cannot be a place to work in on a server, or nothing when it can: it must be a full path in the
    # style of that server, and not the whole disk. (The server checks its own system folders again on its side.)
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Path,

        [switch] $Windows
    )

    # (A path arrives without its last separator: "C:\" as "C:", "/" as an empty path)
    if ($Windows) {
        if ($Path -match '^[A-Za-z]:\\?$') { return 'is a whole drive; name a folder in it.' }
        if ($Path -notmatch '^[A-Za-z]:\\') { return 'must be a full Windows path, like D:\Logs.' }
    }
    else {
        if ($Path -eq '') { return 'is the whole disk; name a folder in it.' }
        if (-not $Path.StartsWith('/')) { return 'must be a full Linux path, like /var/log/app.' }
    }
    if ($Path -match '(^|[\\/])\.\.?([\\/]|$)') { return 'must not contain . or .. parts.' }
    return $null
}

function Test-LambekInsideFolder {
    # True when a path is a folder or the inside of another one; Windows paths ignore case, Linux paths do not
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string] $Path,

        [Parameter(Mandatory)]
        [string] $Folder,

        [switch] $Windows
    )

    $separator = if ($Windows) { '\' } else { '/' }
    $comparison = if ($Windows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    return $Path.Equals($Folder, $comparison) -or $Path.StartsWith($Folder + $separator, $comparison)
}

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
