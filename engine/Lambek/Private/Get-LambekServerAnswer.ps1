function Get-LambekServerAnswer {
    # Each server of a plan and what it answered. Many servers are asked at once, at most Throttle at a time (as
    # Ansible's forks): each request is started, then the answers are gathered as they come, so a server that is
    # off costs its own time and nobody else's. A server that cannot be reached in time is said as such; the others
    # go on. A server left out by the simulation is not asked again. With MaxFailures, once more servers than that
    # have failed, those not asked yet are skipped (as Ansible's max_fail_percentage); and never more are asked at
    # once than may still fail plus one, so no more than one server too many can fail. With none allowed, the
    # servers go one after the other (as Ansible's serial: 1). Each server says to the app where it is (Waiting, Working, then its answer and count), so its row
    # fills in while the others work. The answers come back in the order of the inventory, whatever the order they
    # came in
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [ValidateSet('Simulate', 'Run')]
        [string] $Mode,

        [hashtable] $Expected = @{},

        # The servers the simulation left out, with why
        [object[]] $LeftOut = @(),

        [int] $TimeoutSeconds = 60,

        # How many servers are asked at the same time
        [ValidateRange(1, 256)]
        [int] $Throttle = 10,

        # How many servers may fail before those not asked yet are skipped (-1: any number)
        [ValidateRange(-1, 100000)]
        [int] $MaxFailures = -1,

        # (the same as -MaxFailures 0)
        [switch] $StopOnFailure
    )

    $out = @{}
    foreach ($server in $LeftOut) { $out[$server.Name] = $server }
    $order = @($Plan.Targets)
    $answers = @{}
    $wanted = $(if ($Mode -eq 'Run') { 'Completed' } else { 'Ready' })
    if ($StopOnFailure) { $MaxFailures = 0 }

    # (the simulation asks each server first, so it is the one that finds which Windows servers are off: they are not
    # asked, and the others do not wait for them)
    $off = @{}
    if ($Mode -eq 'Simulate') { $off = Get-LambekServerOff -Servers @($order | Where-Object { -not $out.ContainsKey($_.Name) }) }

    foreach ($server in $order) {
        if ($off.ContainsKey($server.Name)) { continue }
        $state = $(if ($out.ContainsKey($server.Name)) { $out[$server.Name].Status } else { 'Waiting' })
        Send-LambekProgress -Stage $Mode -Server $server.Name -State $state
    }

    # What a server answered, said to the app as soon as it is there
    $done = {
        param($Name, $Found)
        $answers[$Name] = $Found
        $count = 0
        foreach ($step in @($Found.Steps)) { if ($step.PSObject.Properties['Count']) { $count += [int] $step.Count } }
        Send-LambekProgress -Stage $Mode -Server $Name -State $Found.Status -Count ([int] $count)
    }

    $queue = [System.Collections.Generic.Queue[object]]::new()
    foreach ($server in $order) {
        if ($out.ContainsKey($server.Name)) {
            $left = $out[$server.Name]
            $answers[$server.Name] = [pscustomobject]@{ Name = $server.Name; Status = $left.Status; Reason = $left.Reason; Fingerprint = ''; Steps = @(); LeftOut = $true }
        }
        elseif ($off.ContainsKey($server.Name)) {
            & $done $server.Name ([pscustomobject]@{ Name = $server.Name; Status = 'Unreachable'; Reason = $off[$server.Name]; Fingerprint = ''; Steps = @(); LeftOut = $false })
        }
        else { $queue.Enqueue($server) }
    }

    $running = [System.Collections.Generic.List[object]]::new()
    $stopped = $false
    $total = $queue.Count
    $failed = 0
    # A server that did not do what was asked counts as failed; past the limit, the others are not asked
    while ($queue.Count -gt 0 -or $running.Count -gt 0) {
        # Start as many as allowed: Throttle at most, and no more than may still fail plus one
        $room = $Throttle
        if ($MaxFailures -ge 0) { $room = [math]::Min($Throttle, $MaxFailures - $failed + 1) }
        while (-not $stopped -and $queue.Count -gt 0 -and $running.Count -lt $room) {
            $server = $queue.Dequeue()
            $request = @{ Mode = $Mode; Steps = @($Plan.ServerScripts[$server.Name]) }
            if ($Mode -eq 'Run') { $request['Expected'] = [string] $Expected[$server.Name] }
            Send-LambekProgress -Stage $Mode -Server $server.Name -State 'Working'
            try { $running.Add((Start-LambekServerRequest -Server $server -Request $request -Seconds ($TimeoutSeconds + 30))) }
            catch {
                & $done $server.Name ([pscustomobject]@{ Name = $server.Name; Status = 'Unreachable'; Reason = $_.Exception.Message; Fingerprint = ''; Steps = @(); LeftOut = $false })
                $failed++
                if ($MaxFailures -ge 0 -and $failed -gt $MaxFailures) { $stopped = $true }
            }
        }
        # (past the limit, the servers not asked yet are skipped, and say how many failed)
        if ($stopped) {
            $why = $(if ($MaxFailures -eq 0) { 'A server before it failed.' } else { "$failed of $total servers failed, at most $MaxFailures may." })
            while ($queue.Count -gt 0) {
                $name = $queue.Dequeue().Name
                Send-LambekProgress -Stage $Mode -Server $name -State 'Skipped'
                $answers[$name] = [pscustomobject]@{ Name = $name; Status = 'Skipped'; Reason = $why; Fingerprint = ''; Steps = @(); LeftOut = $false; Failed = $failed; Of = $total; Limit = $MaxFailures }
            }
        }

        # Gather the answers that came
        $came = $false
        foreach ($handle in @($running)) {
            $name = $handle.Server.Name
            try {
                $answer = Receive-LambekServerRequest -Handle $handle
                if ($null -eq $answer) { continue }
                $found = [pscustomobject]@{
                    Name        = $name
                    Status      = [string] $answer['Status']
                    Reason      = [string] $answer['Reason']
                    Fingerprint = [string] $answer['Fingerprint']
                    Steps       = @($answer['Steps'] | ForEach-Object { [pscustomobject] $_ })
                    LeftOut     = $false
                }
                # (why it cannot, as its first step that failed says it: "Failed" alone says nothing)
                if (-not $found.Reason -and $found.Status -eq 'Failed') { $found.Reason = "$(@($found.Steps | Where-Object { $_.PSObject.Properties['Error'] -and $_.Error } | Select-Object -First 1 | ForEach-Object { $_.Error }))".TrimEnd('.') }
            }
            catch {
                $found = [pscustomobject]@{ Name = $name; Status = 'Unreachable'; Reason = $_.Exception.Message; Fingerprint = ''; Steps = @(); LeftOut = $false }
            }
            [void] $running.Remove($handle)
            $came = $true
            & $done $name $found
            if ($found.Status -ne $wanted) { $failed++ }
            if ($MaxFailures -ge 0 -and $failed -gt $MaxFailures) { $stopped = $true }
        }
        if (-not $came -and $running.Count -gt 0) { Start-Sleep -Milliseconds 50 }
    }

    # (the servers still working when the limit was passed may have failed too: the skipped ones say the last count)
    if ($stopped -and $MaxFailures -gt 0) {
        foreach ($found in @($answers.Values | Where-Object { $_.Status -eq 'Skipped' -and $_.PSObject.Properties['Limit'] })) {
            $found.Failed = $failed
            $found.Reason = "$failed of $total servers failed, at most $MaxFailures may."
        }
    }

    foreach ($server in $order) { $answers[$server.Name] }
}
