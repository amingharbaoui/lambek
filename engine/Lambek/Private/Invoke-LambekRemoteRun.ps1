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
