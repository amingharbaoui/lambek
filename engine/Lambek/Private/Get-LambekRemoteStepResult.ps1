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
