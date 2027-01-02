function Test-LambekServerList {
    # The state of every server of the inventory, all asked at once, so one that is off makes nobody wait for the
    # others: a Windows server whose port does not open in a moment is off (a session to it would wait much longer to
    # say so), and the Linux ones are started together, then read as they answer
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Servers,

        [int] $KnockSeconds = 3
    )

    $states = @{}
    $running = [System.Collections.Generic.List[object]]::new()
    foreach ($server in $Servers | Where-Object Transport -NE 'WinRM') {
        try { $running.Add((Start-LambekServerRequest -Server $server -Request @{ Mode = 'Simulate'; Steps = @() } -Seconds 20)) }
        catch { $states[$server.Name] = Get-LambekServerState -Name $server.Name -Problem $_.Exception.Message }
    }

    $off = Get-LambekServerOff -Servers $Servers -KnockSeconds $KnockSeconds
    foreach ($server in $Servers | Where-Object Transport -EQ 'WinRM') {
        if ($off.ContainsKey($server.Name)) { $states[$server.Name] = Get-LambekServerState -Name $server.Name -Problem $off[$server.Name] }
        else { $states[$server.Name] = Test-LambekServer -Server $server }
    }

    while ($running.Count -gt 0) {
        foreach ($handle in $running.ToArray()) {
            $name = $handle.Server.Name
            try {
                $answer = Receive-LambekServerRequest -Handle $handle
                if ($null -eq $answer) { continue }
                $states[$name] = Get-LambekServerState -Name $name -Answer $answer
            }
            catch { $states[$name] = Get-LambekServerState -Name $name -Problem $_.Exception.Message }
            [void] $running.Remove($handle)
        }
        if ($running.Count -gt 0) { Start-Sleep -Milliseconds 50 }
    }
    return $states
}
