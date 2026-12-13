function Get-LambekSimulation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [int] $TimeoutSeconds = 60
    )

    # A plan for servers is simulated on each of them, by their endpoint
    if (@(Get-LambekPlanTarget -Plan $Plan).Count -gt 0) { return Get-LambekRemoteSimulation -Plan $Plan -TimeoutSeconds $TimeoutSeconds }

    $results = [System.Collections.Generic.List[object]]::new()
    $fingerprint = [System.Collections.Generic.List[string]]::new()
    $status = 'Ready'
    # Whether the plan waits for a yes: a change does, unless all it does is add what is not there yet
    $adds = $true

    foreach ($number in $Plan.Order) {
        $step = $Plan.Steps[$number - 1]
        Send-LambekProgress -Stage 'Simulate' -Step $number -Percent (100 * [array]::IndexOf(@($Plan.Order), $number) / @($Plan.Order).Count)
        $affected = @()
        $summary = $null
        $bytes = 0L
        $stepStatus = 'Ready'
        $message = $null

        if ($step.Output -eq 'code') {
            $message = 'Generates code only, nothing is changed.'
        }
        elseif ($step.Output -eq 'audit') {
            $message = 'Reads the audit log only, nothing is changed.'
        }
        elseif ($step.Output -eq 'mcp') {
            # MCP tools have no dry run: the simulation shows the exact call and sends nothing
            $call = $step.Script | ConvertFrom-Json -AsHashtable
            $message = "Would call $($call.tool) on $($call.server). Nothing was sent."
            $fingerprint.Add("mcp|$($step.Script)")
        }
        else {
            # Every command that is not read-only must support -WhatIf
            $pack = (Get-LambekAction -Id $step.Action).Pack
            $commands = $pack.Commands
            foreach ($name in $commands) {
                # (path arithmetic and discarding output change nothing either)
                $isReadOnly = $name -match '^(Get|Select|Where|Sort|Measure|Test|Group|Format)-' -or $name -in 'Join-Path', 'Split-Path', 'Out-Null'
                $supportsWhatIf = (Get-Command -Name $name).Parameters.ContainsKey('WhatIf')
                if (-not $isReadOnly -and -not $supportsWhatIf) {
                    throw "Command '$name' cannot be simulated because it does not support -WhatIf."
                }
            }

            # Run with -WhatIf in the sandbox
            $run = Invoke-LambekSandbox -Script $step.Script -Commands $commands -Modules $pack.Modules -Programs $pack.Programs -Simulate -TimeoutSeconds $TimeoutSeconds

            if (-not $run.Succeeded) {
                $stepStatus = 'Failed'
                $message = $run.Error
                $status = 'Failed'
            }
            elseif ($run.Items.Count -gt 0) {
                if ($step.Risk -ne 'low' -and -not (Test-LambekAdditive -Step $step -Items @($run.Items))) { $adds = $false }
                # (files are summed up in numbers; services, processes and disks are said by their rows)
                if (Test-LambekFileItem -Item $run.Items[0]) { $summary = Get-LambekItemSummary -Items @($run.Items) }
                foreach ($item in $run.Items) {
                    $affected += Get-LambekItemName -Item $item
                    if ($item.PSObject.Properties['Length'] -and $item.Length -is [long]) { $bytes += $item.Length }
                    $fingerprint.Add((Get-LambekItemKey -Item $item))
                }
            }
            elseif ($step.Script -match '\$items\s*=') {
                # The action works on the items it selects: none selected, nothing changes
                foreach ($path in $step.Writes) { $fingerprint.Add("$path|none") }
            }
            else {
                # The action creates something: what it writes is what changes
                foreach ($path in $step.Writes) {
                    $affected += $path
                    $fingerprint.Add("$path|$(Test-Path -LiteralPath $path)")
                }
            }
        }

        if ($step.Risk -ne 'low' -and $step.Output -ne 'command') { $adds = $false }
        if (-not $message) {
            $message = "$($step.Action) would affect $($affected.Count) item(s)."
        }

        $results.Add([pscustomobject]@{
                Step     = $step.Step
                Action   = $step.Action
                Risk     = $step.Risk
                Status   = $stepStatus
                Count    = $affected.Count
                Bytes    = $bytes
                Affected = $affected
                Summary  = $summary
                Message  = $message
            })
    }

    # State hash: the exact files the plan would touch
    $sorted = $fingerprint | Sort-Object
    $stateHash = Get-LambekHash -Text ($sorted -join "`n")
    return Get-LambekSimulationResult -Plan $Plan -Results $results.ToArray() -Status $status -StateHash $stateHash -Adds $adds
}

function Get-LambekSimulationResult {
    # What a simulation says, here or on servers: its steps, the state they found, whether a yes is asked, and for
    # what cannot be undone the code to type
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Results,

        [Parameter(Mandatory)]
        [string] $Status,

        [Parameter(Mandatory)]
        [string] $StateHash,

        [bool] $Adds = $false,

        # On servers: what each of them said
        [object[]] $Servers
    )

    # What cannot be undone: a high-risk step that changes something and whose action does not keep it (a deletion
    # without Permanent goes to Lambek's trash), or a high-risk call to a tool. Only then is a code typed: the number
    # of items that would go for good, so typing it says they were counted; a call that names no items keeps a code
    $final = @($results | Where-Object {
            $_.Risk -eq 'high' -and ($_.Count -gt 0 -or $Plan.Steps[$_.Step - 1].Output -eq 'mcp') -and -not (Test-LambekReversible -Step $Plan.Steps[$_.Step - 1])
        })
    $confirmationCode = $null
    if ($final.Count -gt 0) {
        $lost = ($final | Measure-Object -Property Count -Sum).Sum
        $confirmationCode = $(if ($lost -gt 0) { [string] $lost } else { $Plan.PlanHash.Substring(0, 6).ToUpperInvariant() })
    }

    return [pscustomobject]@{
        PSTypeName       = 'Lambek.Simulation'
        Status           = $status
        Risk             = $Plan.Risk
        PlanHash         = $Plan.PlanHash
        StateHash        = $stateHash
        ConfirmationCode = $confirmationCode
        Final            = $final.Count -gt 0
        Asks             = $Plan.Risk -ne 'low' -and -not ($Plan.Risk -eq 'medium' -and $adds)
        Steps            = @($results)
        Servers          = @($Servers | Where-Object { $null -ne $_ })
    }
}

function Test-LambekReversible {
    # Whether what a step changes can be brought back: its action says so, on the values it was given ("Reversible":
    # "!Permanent" for a deletion that goes to Lambek's trash)
    param([pscustomobject] $Step)

    if (-not $Step.Action) { return $false }
    $action = (Get-LambekAction -Id $Step.Action).Action
    return [bool] ($action.ContainsKey('Reversible') -and (Test-LambekCondition -Condition $action.Reversible -Parameters $Step.Parameters))
}

function Test-LambekRecoverable {
    # Whether everything a simulated plan would change can be brought back: each step that changes something does
    # it in a way its action keeps (to the trash)
    param([pscustomobject] $Plan, [pscustomobject] $Simulation)

    $changing = @($Simulation.Steps | Where-Object { $_.Count -gt 0 -and $_.Risk -ne 'low' })
    if ($changing.Count -eq 0) { return $false }
    return @($changing | Where-Object { -not (Test-LambekReversible -Step $Plan.Steps[$_.Step - 1]) }).Count -eq 0
}
