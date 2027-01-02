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
        $affected = [System.Collections.Generic.List[string]]::new()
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
            # Every command the script calls that is not read-only must support -WhatIf (a pack may list commands that
            # only the code it generates uses, such as Describe and It of Pester)
            $pack = (Get-LambekAction -Id $step.Action).Pack
            $commands = $pack.Commands
            $tokens = $null
            $errors = $null
            $scriptAst = [System.Management.Automation.Language.Parser]::ParseInput($step.Script, [ref] $tokens, [ref] $errors)
            $called = @($scriptAst.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
            foreach ($name in @($commands | Where-Object { $_ -in $called })) {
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
                $read = [LambekFileItems]::Read($run.Items)
                if ($read) {
                    $affected.AddRange($read.Names)
                    $fingerprint.AddRange($read.Keys)
                    $bytes = $read.Bytes
                }
                else {
                    foreach ($item in $run.Items) {
                        $affected.Add((Get-LambekItemName -Item $item))
                        if ($item.PSObject.Properties['Length'] -and $item.Length -is [long]) { $bytes += $item.Length }
                        $fingerprint.Add((Get-LambekItemKey -Item $item))
                    }
                }
            }
            elseif ($step.Script -match '\$items\s*=') {
                # The action works on the items it selects: none selected, nothing changes
                foreach ($path in $step.Writes) { $fingerprint.Add("$path|none") }
            }
            else {
                # The action creates something: what it writes is what changes
                foreach ($path in $step.Writes) {
                    $affected.Add($path)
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
                Affected = $affected.ToArray()
                Summary  = $summary
                Message  = $message
            })
    }

    # State hash: the exact files the plan would touch
    $fingerprint.Sort([System.StringComparer]::Ordinal)
    $stateHash = Get-LambekHash -Text ($fingerprint -join "`n")
    return Get-LambekSimulationResult -Plan $Plan -Results $results.ToArray() -Status $status -StateHash $stateHash -Adds $adds
}
