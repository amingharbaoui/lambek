function Get-LambekServer {
    <#
    .SYNOPSIS
        Lists the servers of the inventory, all of them, by name or by group.
    .DESCRIPTION
        Reads the inventory (servers.psd1 in the Lambek data folder, or the file given with -Path) and checks it: an
        inventory with a mistake is refused as a whole, with every problem listed. Names and groups are found whatever
        their case. A name or a group that is not in the inventory is an error that names what is there, and the
        servers that were found are still returned.
    .PARAMETER Name
        Server names, like WIN01. Without -Name and -Group, every server is returned.
    .PARAMETER Group
        Group names, like web: every server of those groups.
    .PARAMETER Path
        The inventory to read; by default servers.psd1 in the Lambek data folder.
    .EXAMPLE
        Get-LambekServer
        Every server of the inventory.
    .EXAMPLE
        Get-LambekServer -Name WIN01, LNX01 | Format-Table Name, Transport, Address, Roots
    .EXAMPLE
        Get-LambekServer -Group linux -Path ./servers.example.psd1
    #>
    [CmdletBinding(DefaultParameterSetName = 'All')]
    [OutputType('Lambek.Server')]
    param(
        [Parameter(ParameterSetName = 'Name', Mandatory, Position = 0, ValueFromPipeline)]
        [ValidateNotNullOrEmpty()]
        [string[]] $Name,

        [Parameter(ParameterSetName = 'Group', Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string[]] $Group,

        [ValidateNotNullOrEmpty()]
        [string] $Path = $script:Inventory.Path
    )

    begin {
        $servers = @(Read-LambekInventory -Path $Path)
        # The same server is returned once, even when it is named twice or is in two of the groups asked for
        $returned = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    }

    process {
        switch ($PSCmdlet.ParameterSetName) {
            'All' {
                foreach ($server in $servers) { if ($returned.Add($server.Name)) { $server } }
            }
            'Name' {
                foreach ($item in $Name) {
                    $found = $servers | Where-Object Name -eq $item
                    if (-not $found) {
                        $knownNames = if ($servers.Count) { ($servers.Name | Sort-Object) -join ', ' } else { 'none' }
                        Write-Error -Message "There is no server '$item' in the inventory (servers: $knownNames)." -Category ObjectNotFound -TargetObject $item
                        continue
                    }
                    if ($returned.Add($found.Name)) { $found }
                }
            }
            'Group' {
                foreach ($item in $Group) {
                    $found = @($servers | Where-Object { $_.Groups -contains $item })
                    if ($found.Count -eq 0) {
                        $knownGroups = @($servers.Groups | Sort-Object -Unique)
                        $list = if ($knownGroups.Count) { $knownGroups -join ', ' } else { 'none' }
                        Write-Error -Message "There is no group '$item' in the inventory (groups: $list)." -Category ObjectNotFound -TargetObject $item
                        continue
                    }
                    foreach ($server in $found) { if ($returned.Add($server.Name)) { $server } }
                }
            }
        }
    }
}
