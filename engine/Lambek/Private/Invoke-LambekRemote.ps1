function Send-LambekServerRequest {
    <#
    .SYNOPSIS
        Sends one request to the endpoint of a server and returns its answer.
    .DESCRIPTION
        Starts the request (Start-LambekServerRequest), then waits for its answer (Receive-LambekServerRequest). Many
        servers are asked at once by starting them all first: see Get-LambekServerAnswer.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Server,

        [Parameter(Mandatory)]
        [hashtable] $Request,

        [ValidateRange(1, 3600)]
        [int] $TimeoutSeconds = 60
    )

    $handle = Start-LambekServerRequest -Server $Server -Request $Request -Seconds ($TimeoutSeconds + 30)
    while ($true) {
        $answer = Receive-LambekServerRequest -Handle $handle
        if ($null -ne $answer) { return $answer }
        Start-Sleep -Milliseconds 50
    }
}

function Start-LambekServerRequest {
    <#
    .SYNOPSIS
        Starts one request to the endpoint of a server, without waiting for its answer.
    .DESCRIPTION
        A Windows server is reached with PowerShell Remoting (WinRM) on its JEA endpoint "Lambek": the session can run
        Invoke-LambekEndpoint and nothing else, as the account JEA gives it. The request is passed as a parameter of
        that one command, never as a script. A Linux server is reached with SSH, where the server runs its endpoint and
        nothing else (ForceCommand); the request goes on standard input. What comes back is a handle that
        Receive-LambekServerRequest asks until the answer is there, or until Seconds have gone by.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Sends a request to the endpoint of a server, which checks it and simulates or runs only what was approved; nothing changes here.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Server,

        [Parameter(Mandatory)]
        [hashtable] $Request,

        # How long the server has to answer, from now
        [ValidateRange(1, 3600)]
        [int] $Seconds = 90
    )

    $json = $Request | ConvertTo-Json -Depth 8 -Compress
    $deadline = [datetime]::UtcNow.AddSeconds($Seconds)
    switch ($Server.Transport) {
        'WinRM' {
            # (opening the session waits for the server, at most 15 seconds; the command itself runs on its own)
            $options = New-PSSessionOption -OpenTimeout ([Math]::Min(15, $Seconds) * 1000) -OperationTimeout ($Seconds * 1000)
            $session = New-PSSession -ComputerName $Server.Address -Port $Server.Port -ConfigurationName 'Lambek' -SessionOption $options -ErrorAction Stop
            $shell = [powershell]::Create()
            $shell.Runspace = $session.Runspace
            [void] $shell.AddCommand('Invoke-LambekEndpoint').AddParameter('Request', $json)
            return [pscustomobject]@{ Server = $Server; Deadline = $deadline; Session = $session; Shell = $shell; Pending = $shell.BeginInvoke() }
        }
        'SSH' {
            return (Start-LambekSshRequest -Server $Server -Json $json -Seconds $Seconds -Deadline $deadline)
        }
        default {
            throw "$($Server.Name) is reached with $($Server.Transport), which Lambek cannot do yet."
        }
    }
}

function Start-LambekSshRequest {
    <#
    .SYNOPSIS
        Starts one request to the endpoint of a Linux server over SSH.
    .DESCRIPTION
        Uses the OpenSSH client of this machine (built into Windows 10 and 11) with its usual keys. Signing in never
        asks anything (BatchMode): a missing key is an error, never a password prompt. The first time, the key of the
        server is learned and kept in known_hosts; a different key later is refused. The request goes on standard
        input: the server runs its endpoint whatever command is asked (ForceCommand), so none is sent.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Starts ssh to send a request to the endpoint of a server, which checks it and simulates or runs only what was approved; nothing changes here.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Server,

        [Parameter(Mandatory)]
        [string] $Json,

        [int] $Seconds = 90,

        [datetime] $Deadline = [datetime]::UtcNow.AddSeconds(90)
    )

    $ssh = Get-Command -Name 'ssh' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $ssh) { throw 'The OpenSSH client (ssh) is not on this machine. On Windows: Settings, Optional features, OpenSSH Client.' }

    $start = [System.Diagnostics.ProcessStartInfo]::new($ssh.Source)
    foreach ($argument in @('-T', '-p', [string] $Server.Port, '-o', 'BatchMode=yes', '-o', "ConnectTimeout=$([Math]::Min(15, $Seconds))",
            '-o', 'StrictHostKeyChecking=accept-new', '-l', $Server.User, $Server.Address)) {
        $start.ArgumentList.Add($argument)
    }
    $start.UseShellExecute = $false
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = [System.Text.Encoding]::UTF8

    $process = [System.Diagnostics.Process]::Start($start)
    $output = $process.StandardOutput.ReadToEndAsync()
    $errors = $process.StandardError.ReadToEndAsync()
    $process.StandardInput.Write($Json)
    $process.StandardInput.Close()
    return [pscustomobject]@{ Server = $Server; Deadline = $Deadline; Process = $process; Output = $output; Errors = $errors }
}

function Receive-LambekServerRequest {
    <#
    .SYNOPSIS
        The answer of a request started with Start-LambekServerRequest, or nothing while it is not there yet.
    .DESCRIPTION
        Returns the answer once the server gave it, and closes what the request had opened. Throws when the server
        said it could not (an error of ssh or of the session), or when its time is up: then the request is stopped.
        (A handle that already holds its Answer, or its Problem, gives it at once: that is how tests stand in for a
        server.)
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Handle
    )

    $name = $Handle.Server.Name
    if ($Handle.PSObject.Properties['Problem']) { throw $Handle.Problem }
    if ($Handle.PSObject.Properties['Answer']) { return $Handle.Answer }

    if ($Handle.PSObject.Properties['Process']) {
        $process = $Handle.Process
        if (-not $process.HasExited) {
            if ([datetime]::UtcNow -lt $Handle.Deadline) { return $null }
            $process.Kill($true)
            $process.Dispose()
            throw "$name did not answer in time."
        }
        try {
            $lines = @($Handle.Output.GetAwaiter().GetResult() -split "`r?`n" | Where-Object { $_.Trim() })
            if ($lines.Count -eq 0) {
                $said = ($Handle.Errors.GetAwaiter().GetResult() -split "`r?`n" | Where-Object { $_.Trim() }) -join ' '
                throw "$($name): $(if ($said) { $said } else { 'no answer' })"
            }
            return (ConvertFrom-LambekServerAnswer -Name $name -Text $lines[-1])
        }
        finally {
            $process.Dispose()
        }
    }

    $shell = $Handle.Shell
    if (-not $Handle.Pending.IsCompleted) {
        if ([datetime]::UtcNow -lt $Handle.Deadline) { return $null }
        $shell.Stop()
        $shell.Dispose()
        Remove-PSSession -Session $Handle.Session
        throw "$name did not answer in time."
    }
    try {
        $output = @($shell.EndInvoke($Handle.Pending))
        if ($shell.Streams.Error.Count -gt 0) { throw $shell.Streams.Error[0].ToString() }
        if ($output.Count -eq 0) { throw "$name gave no answer." }
        return (ConvertFrom-LambekServerAnswer -Name $name -Text ([string] $output[-1]))
    }
    finally {
        $shell.Dispose()
        Remove-PSSession -Session $Handle.Session
    }
}

function ConvertFrom-LambekServerAnswer {
    # The answer of a server's endpoint, read from its JSON. Anything else (a page of a proxy, a message of the
    # system, half an answer) is never taken for one, and is said in words a person can act on
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Text
    )

    $answer = $null
    try { $answer = $Text | ConvertFrom-Json -AsHashtable -ErrorAction Stop }
    catch { $answer = $null }
    if ($answer -isnot [hashtable] -or -not $answer.ContainsKey('Status')) {
        throw "$Name answered, but not as the Lambek endpoint does: is the endpoint installed there?"
    }
    return $answer
}

function Get-LambekRemoteSimulation {
    # The simulation of a plan for servers: each server's endpoint pretends the steps with its own script and says
    # what they would touch. A server that cannot be reached, or refuses, is left out and said so: the others go on.
    # The plan can run when at least one server is ready and none of them found a step it cannot do
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [int] $TimeoutSeconds = 60
    )

    # (the servers the user left out are not asked: nothing will be done there, and the answer says so)
    $dropped = @(if ($Plan.PSObject.Properties['Dropped']) { $Plan.Dropped | ForEach-Object { [pscustomobject]@{ Name = $_; Status = 'Dropped'; Reason = '' } } })
    $servers = @(Get-LambekServerAnswer -Plan $Plan -Mode Simulate -LeftOut $dropped -TimeoutSeconds $TimeoutSeconds)
    $ready = @($servers | Where-Object Status -EQ 'Ready')
    # (with no server ready, every step says what each server answered)
    $asked = $(if ($ready.Count -gt 0) { $ready } else { $servers })
    $results = @(foreach ($number in $Plan.Order) {
            $step = $Plan.Steps[$number - 1]
            Send-LambekProgress -Stage 'Simulate' -Step $number -Percent (100 * [array]::IndexOf(@($Plan.Order), $number) / @($Plan.Order).Count)
            Get-LambekRemoteStepResult -Step $step -Servers $asked
        })
    $status = $(if ($ready.Count -eq 0 -or @($results | Where-Object Status -EQ 'Failed').Count -gt 0) { 'Failed' } else { 'Ready' })
    $state = Get-LambekHash -Text ((@($servers | Sort-Object Name | ForEach-Object { "$($_.Name)|$($_.Status)|$($_.Fingerprint)" })) -join "`n")
    return Get-LambekSimulationResult -Plan $Plan -Results $results -Status $status -StateHash $state -Adds $false -Servers $servers
}

function Invoke-LambekRemoteRun {
    # Runs an approved plan for servers: simulated again first (the files must be those that were approved, on the
    # same servers), then on each server that was ready, which runs only if its own files are still those it
    # simulated. A server left out by the simulation is not asked, and says why. Some servers may fail before the
    # others are left alone: none for a plan of high risk, a quarter of them for another change, any number for a
    # reading
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [pscustomobject] $Approval,

        [Parameter(Mandatory)]
        [string] $PlanHash,

        [string] $AuditPath,

        [int] $TimeoutSeconds = 60
    )

    $fresh = Get-LambekRemoteSimulation -Plan $Plan -TimeoutSeconds $TimeoutSeconds
    $ready = @($fresh.Servers | Where-Object Status -EQ 'Ready')
    $reason = $null
    if ($ready.Count -eq 0) { $reason = "No server can run this plan now: $((@($fresh.Servers) | ForEach-Object { "$($_.Name): $(if ($_.Reason) { $_.Reason } else { $_.Status })" }) -join '; ')" }
    elseif ($fresh.Status -ne 'Ready') { $reason = "A server cannot run this plan now: $((@($fresh.Steps | Where-Object Status -EQ 'Failed') | ForEach-Object Message) -join '; ')" }
    elseif ($null -ne $Approval -and $fresh.StateHash -ne $Approval.StateHash) { $reason = 'The servers or their files changed since the approval. Simulate and approve again.' }
    if ($reason) {
        Write-LambekAudit -Path $AuditPath -EventName 'Refused' -PlanHash $PlanHash -Detail $reason
        return [pscustomobject]@{ PSTypeName = 'Lambek.Execution'; Status = 'Refused'; Reason = $reason; PlanHash = $PlanHash; Steps = @(); Servers = @(); AuditPath = $AuditPath }
    }

    $expected = @{}
    foreach ($server in $ready) { $expected[$server.Name] = $server.Fingerprint }
    $leftOut = @($fresh.Servers | Where-Object Status -NE 'Ready')
    # How many servers may fail before the ones not asked yet are left alone: none when a step cannot be undone (one
    # server at a time, as Ansible's serial: 1), a quarter for another change (as the 25 % Kubernetes lets go down
    # in a rolling update; under four servers that is none), no limit for a reading that changes nothing
    $limit = switch ($Plan.Risk) {
        'high' { 0 }
        'low' { -1 }
        default { [int] [math]::Floor($ready.Count * 0.25) }
    }
    $servers = @(Get-LambekServerAnswer -Plan $Plan -Mode Run -Expected $expected -LeftOut $leftOut -TimeoutSeconds $TimeoutSeconds -MaxFailures $limit)
    # Each server's steps in the one audit log of this machine, with the server they ran on
    foreach ($server in $servers) {
        foreach ($answer in $server.Steps) {
            $eventName = $(if ($answer.Status -eq 'Completed') { 'StepCompleted' } else { 'StepFailed' })
            $detail = "$($answer.Count) item(s)"
            if ($answer.Error) { $detail = [string] $answer.Error }
            Write-LambekAudit -Path $AuditPath -EventName $eventName -PlanHash $PlanHash -Step ([int] $answer.Step) -Action $Plan.Steps[[int] $answer.Step - 1].Action -Server $server.Name -Detail $detail
        }
        # (a server the user left out did not fail: the plan was never for it)
        if ($server.Status -notin 'Completed', 'Dropped') { Write-LambekAudit -Path $AuditPath -EventName 'ServerFailed' -PlanHash $PlanHash -Server $server.Name -Detail "$($server.Status) $($server.Reason)".Trim() }
    }

    $ran = @($servers | Where-Object { -not $_.LeftOut })
    $results = @(foreach ($number in $Plan.Order) {
            $step = $Plan.Steps[$number - 1]
            $done = Get-LambekRemoteStepResult -Step $step -Servers $ran -Run
            # The rows of the result, as for this machine, with the server each one is on; an error only when there is one
            $rows = @(foreach ($server in $ran) {
                    $answer = @($server.Steps | Where-Object { [int] $_.Step -eq $number }) | Select-Object -First 1
                    if ($answer) {
                        foreach ($item in @($answer.Items)) {
                            # (a file: its path and size; a row of the system pack: what it says, after its server)
                            if ($item['FullName']) { [pscustomobject]@{ Server = $server.Name; FullName = $item['FullName']; Length = $item['Length'] }; continue }
                            $row = [ordered]@{ Server = $server.Name }
                            foreach ($key in $item.Keys) { $row[$key] = $item[$key] }
                            [pscustomobject] $row
                        }
                    }
                })
            $problem = $(if ($done.Status -eq 'Completed') { $null } else { $done.Message })
            [pscustomobject]@{ Step = $number; Action = $step.Action; Status = $done.Status; Output = $rows; Error = $problem; Count = $done.Count; Summary = $null }
        })
    # (done when every server that was asked did it; one left out before the yes was said then, and is said again)
    $status = $(if (@($ran | Where-Object Status -NE 'Completed').Count -gt 0) { 'Failed' } else { 'Completed' })
    Write-LambekAudit -Path $AuditPath -EventName $status -PlanHash $PlanHash -Detail ((@($servers | ForEach-Object { "$($_.Name) $($_.Status)" })) -join ', ')
    return [pscustomobject]@{ PSTypeName = 'Lambek.Execution'; Status = $status; Reason = $null; PlanHash = $PlanHash; Steps = $results; Servers = $servers; AuditPath = $AuditPath; Learned = @() }
}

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

    foreach ($server in $order) {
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

function Get-LambekRemoteStepResult {
    # One step of the plan, as all its servers said it: what it touches on each ("WIN01: C:\LambekLab\a.log"), how many
    # in all, and what went wrong where
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Step,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Servers,

        [switch] $Run
    )

    $count = 0
    $bytes = 0L
    $affected = [System.Collections.Generic.List[string]]::new()
    $problems = [System.Collections.Generic.List[string]]::new()
    # The items of every server, by name and size, so they are counted and said as the items of this machine are
    $items = [System.Collections.Generic.List[object]]::new()
    $status = $(if ($Run) { 'Completed' } else { 'Ready' })

    if ($Step.Output -eq 'code') {
        return [pscustomobject]@{ Step = $Step.Step; Action = $Step.Action; Risk = $Step.Risk; Status = $status; Count = 0; Bytes = 0L; Affected = @(); Summary = $null; Message = 'Generates code only, nothing is changed.' }
    }
    if ($Step.Output -ne 'command') {
        return [pscustomobject]@{ Step = $Step.Step; Action = $Step.Action; Risk = $Step.Risk; Status = 'Failed'; Count = 0; Bytes = 0L; Affected = @(); Summary = $null; Message = 'A call to a tool cannot run on a server.' }
    }

    foreach ($server in $Servers) {
        $answer = @($server.Steps | Where-Object { [int] $_.Step -eq $Step.Step }) | Select-Object -First 1
        if (-not $answer) {
            $status = 'Failed'
            # (a reason that already names its server is not prefixed twice)
            $said = $(if ($server.Reason) { [string] $server.Reason } else { [string] $server.Status })
            if ($said.StartsWith("$($server.Name): ")) { $said = $said.Substring($server.Name.Length + 2) }
            $problems.Add("$($server.Name): $said")
            continue
        }
        if ($answer.Status -notin 'Ready', 'Completed') {
            $status = 'Failed'
            $problems.Add("$($server.Name): $(if ($answer.Error) { $answer.Error } else { $answer.Status })")
        }
        $count += [int] $answer.Count
        $bytes += [long] $answer.Bytes
        # (a file by its path; a service, a process or a disk by its name)
        foreach ($item in @($answer.Items) | Select-Object -First 50) { $affected.Add("$($server.Name): $(if ($item['FullName']) { $item['FullName'] } else { $item['Name'] })") }
        foreach ($item in @($answer.Items | Where-Object { $_['FullName'] })) {
            $items.Add([pscustomobject]@{ Name = @(([string] $item['FullName']) -split '[\\/]')[-1]; Length = [long] $item['Length'] })
        }
    }
    $summary = $(if ($items.Count -gt 0) { Get-LambekItemSummary -Items $items.ToArray() } else { $null })

    $message = $(if ($problems.Count -gt 0) { $problems -join '; ' } else { "$($Step.Action) would affect $count item(s) on $($Servers.Count) server(s)." })
    return [pscustomobject]@{ Step = $Step.Step; Action = $Step.Action; Risk = $Step.Risk; Status = $status; Count = $count; Bytes = $bytes; Affected = $affected.ToArray(); Summary = $summary; Message = $message }
}
