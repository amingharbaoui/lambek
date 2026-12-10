function Send-LambekServerRequest {
    <#
    .SYNOPSIS
        Sends one request to the endpoint of a server and returns its answer.
    .DESCRIPTION
        A Windows server is reached with PowerShell Remoting (WinRM) on its JEA endpoint "Lambek": the session can run
        Invoke-LambekEndpoint and nothing else, as the account JEA gives it. The request is passed as a parameter of
        that one command, never as a script. A Linux server is reached with SSH (the next step of the work).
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

    $json = $Request | ConvertTo-Json -Depth 8 -Compress
    switch ($Server.Transport) {
        'WinRM' {
            $options = New-PSSessionOption -OpenTimeout 15000 -OperationTimeout (($TimeoutSeconds + 30) * 1000)
            $session = New-PSSession -ComputerName $Server.Address -Port $Server.Port -ConfigurationName 'Lambek' -SessionOption $options -ErrorAction Stop
            $shell = [powershell]::Create()
            try {
                $shell.Runspace = $session.Runspace
                [void] $shell.AddCommand('Invoke-LambekEndpoint').AddParameter('Request', $json)
                $output = @($shell.Invoke())
                if ($shell.Streams.Error.Count -gt 0) { throw $shell.Streams.Error[0].ToString() }
            }
            finally {
                $shell.Dispose()
                Remove-PSSession -Session $session
            }
            if ($output.Count -eq 0) { throw "$($Server.Name) gave no answer." }
            return ([string] $output[-1] | ConvertFrom-Json -AsHashtable)
        }
        default {
            throw "$($Server.Name) is reached with $($Server.Transport), which Lambek cannot do yet."
        }
    }
}

function Get-LambekRemoteSimulation {
    # The simulation of a plan for servers: each server's endpoint pretends the steps with its own script and says
    # what they would touch. One server that cannot be reached or refuses does not hide what the others said
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [int] $TimeoutSeconds = 60
    )

    $servers = @(Get-LambekServerAnswer -Plan $Plan -Mode Simulate -TimeoutSeconds $TimeoutSeconds)
    $results = @(foreach ($number in $Plan.Order) {
            $step = $Plan.Steps[$number - 1]
            Send-LambekProgress -Stage 'Simulate' -Step $number -Percent (100 * [array]::IndexOf(@($Plan.Order), $number) / @($Plan.Order).Count)
            Get-LambekRemoteStepResult -Step $step -Servers $servers
        })
    $status = $(if (@($servers | Where-Object Status -NE 'Ready').Count -gt 0 -or @($results | Where-Object Status -EQ 'Failed').Count -gt 0) { 'Failed' } else { 'Ready' })
    $state = Get-LambekHash -Text ((@($servers | Sort-Object Name | ForEach-Object { "$($_.Name)|$($_.Status)|$($_.Fingerprint)" })) -join "`n")
    return Get-LambekSimulationResult -Plan $Plan -Results $results -Status $status -StateHash $state -Adds $false -Servers $servers
}

function Invoke-LambekRemoteRun {
    # Runs an approved plan for servers: simulated again first (the files must be those that were approved), then
    # on each server, which runs only if its own files are still those it simulated. A failure on one server stops
    # the servers after it when the plan is of high risk; otherwise each server goes on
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
    $reason = $null
    if ($fresh.Status -ne 'Ready') { $reason = "A server cannot run this plan now: $((@($fresh.Servers | Where-Object Status -NE 'Ready') | ForEach-Object { "$($_.Name): $($_.Reason)" }) -join '; ')" }
    elseif ($null -ne $Approval -and $fresh.StateHash -ne $Approval.StateHash) { $reason = 'The files changed since the approval. Simulate and approve again.' }
    if ($reason) {
        Write-LambekAudit -Path $AuditPath -EventName 'Refused' -PlanHash $PlanHash -Detail $reason
        return [pscustomobject]@{ PSTypeName = 'Lambek.Execution'; Status = 'Refused'; Reason = $reason; PlanHash = $PlanHash; Steps = @(); Servers = @(); AuditPath = $AuditPath }
    }

    $expected = @{}
    foreach ($server in $fresh.Servers) { $expected[$server.Name] = $server.Fingerprint }
    $servers = @(Get-LambekServerAnswer -Plan $Plan -Mode Run -Expected $expected -TimeoutSeconds $TimeoutSeconds -StopOnFailure:($Plan.Risk -eq 'high'))
    foreach ($server in $servers) {
        foreach ($answer in $server.Steps) {
            $eventName = $(if ($answer.Status -eq 'Completed') { 'StepCompleted' } else { 'StepFailed' })
            $detail = "$($server.Name): $($answer.Count) item(s)"
            if ($answer.Error) { $detail = "$($server.Name): $($answer.Error)" }
            Write-LambekAudit -Path $AuditPath -EventName $eventName -PlanHash $PlanHash -Step ([int] $answer.Step) -Action $Plan.Steps[[int] $answer.Step - 1].Action -Detail $detail
        }
        if ($server.Status -notin 'Completed') { Write-LambekAudit -Path $AuditPath -EventName 'ServerFailed' -PlanHash $PlanHash -Detail "$($server.Name): $($server.Status) $($server.Reason)" }
    }

    $results = @(foreach ($number in $Plan.Order) {
            $step = $Plan.Steps[$number - 1]
            $done = Get-LambekRemoteStepResult -Step $step -Servers $servers -Run
            [pscustomobject]@{ Step = $number; Action = $step.Action; Status = $done.Status; Output = @($done.Affected); Error = $done.Message; Count = $done.Count; Summary = $null }
        })
    $status = $(if (@($servers | Where-Object Status -NE 'Completed').Count -gt 0) { 'Failed' } else { 'Completed' })
    Write-LambekAudit -Path $AuditPath -EventName $status -PlanHash $PlanHash -Detail ((@($servers | ForEach-Object { "$($_.Name) $($_.Status)" })) -join ', ')
    return [pscustomobject]@{ PSTypeName = 'Lambek.Execution'; Status = $status; Reason = $null; PlanHash = $PlanHash; Steps = $results; Servers = $servers; AuditPath = $AuditPath; Learned = @() }
}

function Get-LambekServerAnswer {
    # Each server of a plan, asked in turn, and what it answered; a server that cannot be reached is said as such.
    # (A server after a failure is skipped when asked to stop there)
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [ValidateSet('Simulate', 'Run')]
        [string] $Mode,

        [hashtable] $Expected = @{},

        [int] $TimeoutSeconds = 60,

        [switch] $StopOnFailure
    )

    $stopped = $false
    foreach ($server in @($Plan.Targets)) {
        $name = $server.Name
        if ($stopped) {
            [pscustomobject]@{ Name = $name; Status = 'Skipped'; Reason = 'A server before it failed.'; Fingerprint = ''; Steps = @() }
            continue
        }
        $request = @{ Mode = $Mode; Steps = @($Plan.ServerScripts[$name]) }
        if ($Mode -eq 'Run') { $request['Expected'] = [string] $Expected[$name] }
        try {
            $answer = Send-LambekServerRequest -Server $server -Request $request -TimeoutSeconds $TimeoutSeconds
            $found = [pscustomobject]@{
                Name        = $name
                Status      = [string] $answer['Status']
                Reason      = [string] $answer['Reason']
                Fingerprint = [string] $answer['Fingerprint']
                Steps       = @($answer['Steps'] | ForEach-Object { [pscustomobject] $_ })
            }
        }
        catch {
            $found = [pscustomobject]@{ Name = $name; Status = 'Unreachable'; Reason = $_.Exception.Message; Fingerprint = ''; Steps = @() }
        }
        $found
        $wanted = $(if ($Mode -eq 'Run') { 'Completed' } else { 'Ready' })
        if ($StopOnFailure -and $found.Status -ne $wanted) { $stopped = $true }
    }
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
            $problems.Add("$($server.Name): $(if ($server.Reason) { $server.Reason } else { $server.Status })")
            continue
        }
        if ($answer.Status -notin 'Ready', 'Completed') {
            $status = 'Failed'
            $problems.Add("$($server.Name): $(if ($answer.Error) { $answer.Error } else { $answer.Status })")
        }
        $count += [int] $answer.Count
        $bytes += [long] $answer.Bytes
        foreach ($item in @($answer.Items) | Select-Object -First 50) { $affected.Add("$($server.Name): $($item.FullName)") }
    }

    $message = $(if ($problems.Count -gt 0) { $problems -join '; ' } else { "$($Step.Action) would affect $count item(s) on $($Servers.Count) server(s)." })
    return [pscustomobject]@{ Step = $Step.Step; Action = $Step.Action; Risk = $Step.Risk; Status = $status; Count = $count; Bytes = $bytes; Affected = $affected.ToArray(); Summary = $null; Message = $message }
}
