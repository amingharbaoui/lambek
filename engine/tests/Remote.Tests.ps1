BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-Module "$PSScriptRoot/../../endpoint/LambekEndpoint/LambekEndpoint.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null

    $module = Get-Module Lambek
    $saved = & $module { $script:Inventory.Path }
    $separator = [IO.Path]::DirectorySeparatorChar

    # Two servers of this machine's kind, each with its folder, a protected folder and its trash in the test folder;
    # the endpoint of each is reached by a direct call instead of the network
    function New-Lab {
        param([int] $Count = 2)
        $lab = Join-Path $TestDrive ([guid]::NewGuid().ToString('N').Substring(0, 8))
        # (a folder both servers may work in, as a share would be)
        $shared = Join-Path $lab 'shared'
        New-Item -ItemType Directory -Path $shared -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $shared 'c.log') -Value 'c'
        $servers = [ordered]@{}
        foreach ($name in @(1..$Count | ForEach-Object { 'SRV{0:d2}' -f $_ })) {
            $root = Join-Path $lab "$name-files"
            $keep = Join-Path $root 'keep'
            $trash = Join-Path $lab "$name-trash"
            New-Item -ItemType Directory -Path $keep, $trash -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $root 'a.log') -Value 'a'
            Set-Content -LiteralPath (Join-Path $root 'b.txt') -Value 'b'
            Set-Content -LiteralPath (Join-Path $keep 'k.log') -Value 'k'
            $config = Join-Path $lab "$name.psd1"
            Set-Content -LiteralPath $config -Value "@{ Roots = '$root', '$shared'; Protected = '$keep'; Trash = '$trash' }"
            $servers[$name] = @{ Root = $root; Keep = $keep; Trash = $trash; Config = $config; Shared = $shared }
        }
        $transport = if ($IsWindows) { 'WinRM' } else { 'SSH' }
        $entries = foreach ($name in $servers.Keys) {
            "$name = @{ Address = '$($name.ToLowerInvariant()).lab'; Transport = '$transport'; Groups = 'lab'; Roots = '$($servers[$name].Root)', '$shared'; Protected = '$($servers[$name].Keep)'; Trash = '$($servers[$name].Trash)' }"
        }
        $inventory = Join-Path $lab 'servers.psd1'
        Set-Content -LiteralPath $inventory -Value "@{`n$($entries -join "`n")`n}"
        & $module { param($path) $script:Inventory.Path = $path } $inventory
        $script:Lab = $servers
        return $servers
    }

    $script:Down = @()
}

AfterAll {
    & $module { param($path) $script:Inventory.Path = $path } $saved
}

Describe 'Invoke-LambekEndpoint' {

    BeforeEach {
        $servers = New-Lab
        $env:LAMBEK_ENDPOINT_CONFIG = $servers['SRV01'].Config
        $root = $servers['SRV01'].Root
    }

    AfterEach { $env:LAMBEK_ENDPOINT_CONFIG = $null }

    It 'refuses a folder outside the roots of the server' {
        $outside = Split-Path -Path $root -Parent
        $answer = Invoke-LambekEndpoint -Request (@{ Mode = 'Simulate'; Steps = @(@{ Step = 1; Script = "`$items = Get-ChildItem -LiteralPath '$outside' -File" }) } | ConvertTo-Json -Depth 4) | ConvertFrom-Json

        $answer.Status | Should -Be 'Refused'
        $answer.Reason | Should -BeLike '*not in a folder Lambek may work in here*'
    }

    It 'refuses a command the server does not allow, whatever Lambek sent' {
        $answer = Invoke-LambekEndpoint -Request (@{ Mode = 'Simulate'; Steps = @(@{ Step = 1; Script = "Invoke-Expression 'Get-Process'" }) } | ConvertTo-Json -Depth 4) | ConvertFrom-Json

        $answer.Status | Should -Be 'Refused'
        $answer.Reason | Should -BeLike '*Invoke-Expression, which is not allowed here*'
    }

    It 'refuses a name alone given as a path, which would be where the endpoint runs' {
        foreach ($script in "`$items = Get-ChildItem -LiteralPath 'logs' -File", "Copy-Item -LiteralPath '$root' -Destination 'elsewhere'") {
            $answer = Invoke-LambekEndpoint -Request (@{ Mode = 'Simulate'; Steps = @(@{ Step = 1; Script = $script }) } | ConvertTo-Json -Depth 4) | ConvertFrom-Json

            $answer.Status | Should -Be 'Refused'
            $answer.Reason | Should -BeLike '*is not a full path*'
        }
    }

    It 'refuses a listing that names no folder' {
        $answer = Invoke-LambekEndpoint -Request (@{ Mode = 'Simulate'; Steps = @(@{ Step = 1; Script = "`$items = Get-ChildItem -File -Recurse" }) } | ConvertTo-Json -Depth 4) | ConvertFrom-Json

        $answer.Status | Should -Be 'Refused'
        $answer.Reason | Should -BeLike '*without naming a folder*'
    }

    It 'refuses a path that climbs out with ..' {
        $answer = Invoke-LambekEndpoint -Request (@{ Mode = 'Simulate'; Steps = @(@{ Step = 1; Script = "`$items = Get-ChildItem -LiteralPath '$root$separator..$separator..' -File" }) } | ConvertTo-Json -Depth 4) | ConvertFrom-Json

        $answer.Reason | Should -BeLike "*climbs out with '..'*"
    }

    It 'never shows nor touches the files of a protected folder' {
        $answer = Invoke-LambekEndpoint -Request (@{ Mode = 'Simulate'; Steps = @(@{ Step = 1; Script = "`$items = Get-ChildItem -LiteralPath '$root' -File -Recurse" }) } | ConvertTo-Json -Depth 4) | ConvertFrom-Json

        $answer.Status | Should -Be 'Ready'
        @($answer.Steps[0].Items.FullName | ForEach-Object { Split-Path -Path $_ -Leaf }) | Should -Be @('a.log', 'b.txt')
    }

    It 'runs only on the files that were approved' {
        $answer = Invoke-LambekEndpoint -Request (@{ Mode = 'Run'; Expected = 'not-this'; Steps = @(@{ Step = 1; Script = "`$items = Get-ChildItem -LiteralPath '$root' -File" }) } | ConvertTo-Json -Depth 4) | ConvertFrom-Json

        $answer.Status | Should -Be 'Refused'
        $answer.Reason | Should -BeLike '*files changed since the approval*'
    }

    It 'works in a JEA session, where Measure-Object and Select-Object are cut down' {
        # (JEA puts functions of these names in the session, without -Sum or -First)
        function global:Measure-Object { param([Parameter(ValueFromPipeline)] $InputObject) process { } }
        function global:Select-Object { param([Parameter(ValueFromPipeline)] $InputObject, [string[]] $Property) process { $InputObject } }
        try {
            $answer = Invoke-LambekEndpoint -Request (@{ Mode = 'Simulate'; Steps = @(@{ Step = 1; Script = "`$items = Get-ChildItem -LiteralPath '$root' -File" }) } | ConvertTo-Json -Depth 4) | ConvertFrom-Json

            $answer.Status | Should -Be 'Ready'
            $answer.Steps[0].Count | Should -Be 2
            $answer.Steps[0].Bytes | Should -BeGreaterThan 0
        }
        finally {
            Remove-Item -Path Function:\Measure-Object, Function:\Select-Object
        }
    }

    It 'says when the server has no settings' {
        $env:LAMBEK_ENDPOINT_CONFIG = Join-Path $TestDrive 'none.psd1'
        $answer = Invoke-LambekEndpoint -Request '{"Mode":"Simulate","Steps":[]}' | ConvertFrom-Json

        $answer.Reason | Should -BeLike '*has no Lambek settings*'
    }
}

Describe 'A plan for servers' {

    BeforeEach {
        $servers = New-Lab
        $script:Down = @()
        # (each server of the lab answers with its own endpoint, at once; a server that is down cannot be reached)
        # (no port of theirs to knock at: they are played here)
        Mock -ModuleName Lambek Get-LambekServerOff { @{} }
        Mock -ModuleName Lambek Start-LambekServerRequest {
            if ($script:Down -contains $Server.Name) { throw "$($Server.Name) cannot be reached." }
            $env:LAMBEK_ENDPOINT_CONFIG = $script:Lab[$Server.Name].Config
            try { return [pscustomobject]@{ Server = $Server; Answer = (Invoke-LambekEndpoint -Request ($Request | ConvertTo-Json -Depth 8) | ConvertFrom-Json -AsHashtable) } }
            finally { $env:LAMBEK_ENDPOINT_CONFIG = $null }
        }
        $audit = Join-Path $TestDrive "audit-$([guid]::NewGuid()).jsonl"
    }

    It 'is simulated on each server, which says what it would touch, and nothing changes' {
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Root) on SRV01"
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit

        $simulation.Status | Should -Be 'Ready'
        $simulation.Servers.Name | Should -Be 'SRV01'
        $simulation.Steps[0].Count | Should -Be 2
        $simulation.Steps[0].Affected | Should -Contain "SRV01: $(Join-Path $servers['SRV01'].Root 'a.log')"
        # (counted as the files of this machine are, so the yes can say what it does)
        $simulation.Steps[0].Summary.Files | Should -Be 2
        Should -Invoke -ModuleName Lambek Start-LambekServerRequest -Times 1 -Exactly
    }

    It 'deletes on each server, into the trash of that server, after a yes, and keeps the protected files' {
        $plan = New-LambekPlan "delete the .log files in $($servers['SRV01'].Root) on SRV01"
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $approval = Approve-LambekPlan -Simulation $simulation -AuditPath $audit
        $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit

        $execution.Status | Should -Be 'Completed'
        $execution.Steps[0].Count | Should -Be 1
        Test-Path -LiteralPath (Join-Path $servers['SRV01'].Root 'a.log') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $servers['SRV01'].Keep 'k.log') | Should -BeTrue
        @(Get-ChildItem -LiteralPath $servers['SRV01'].Trash -Recurse -File).Name | Should -Be 'a.log'
        $step = @(Get-LambekAudit -Path $audit | Where-Object Event -EQ 'StepCompleted')
        $step.Server | Should -Be 'SRV01'
        $step.Detail | Should -Be '1 item(s)'
    }

    It 'runs nothing when the files changed on a server after the yes' {
        $plan = New-LambekPlan "delete the .log files in $($servers['SRV01'].Root) on SRV01"
        $approval = Approve-LambekPlan -Simulation (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit) -AuditPath $audit
        Set-Content -LiteralPath (Join-Path $servers['SRV01'].Root 'new.log') -Value 'new'
        $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit

        $execution.Status | Should -Be 'Refused'
        Test-Path -LiteralPath (Join-Path $servers['SRV01'].Root 'a.log') | Should -BeTrue
    }

    It 'leaves out a server that cannot be reached, says it, and still what the others would do' {
        $script:Down = @('SRV02')
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on the lab servers"
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit

        $plan.Targets.Name | Should -Be @('SRV01', 'SRV02')
        $simulation.Status | Should -Be 'Ready'
        ($simulation.Servers | Where-Object Name -EQ 'SRV02').Status | Should -Be 'Unreachable'
        $simulation.Steps[0].Affected | Should -Be @("SRV01: $(Join-Path $servers['SRV01'].Shared 'c.log')")
        ConvertTo-LambekAnswer -Plan $plan -Simulation $simulation | Should -BeLike '*SRV02: nothing will be done there (it does not answer).*'
    }

    It 'says why when its one server does not answer, and never that nothing matches' {
        $script:Down = @('SRV01')
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Root) on SRV01"
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $text = ConvertTo-LambekAnswer -Plan $plan -Simulation $simulation -Brief

        $text | Should -BeLike '*SRV01: nothing will be done there (it does not answer).*'
        $text | Should -Not -BeLike '*Nothing matches*'
        $simulation.Steps[0].Message | Should -Be 'SRV01: SRV01 cannot be reached.'
    }

    It 'says when what it read on a server found nothing, so the answer is never empty' {
        $empty = Join-Path $servers['SRV01'].Root 'empty'
        New-Item -ItemType Directory -Path $empty -Force | Out-Null
        $plan = New-LambekPlan "list the files in $empty on SRV01"
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit

        $execution.Status | Should -Be 'Completed'
        ConvertTo-LambekAnswer -Plan $plan -Execution $execution -Brief | Should -BeLike '*I found nothing.*'
    }

    It 'runs nothing when no server can be reached, and says what each one answered' {
        $script:Down = @('SRV01', 'SRV02')
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on the lab servers"
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit

        $simulation.Status | Should -Be 'Failed'
        $simulation.Steps[0].Message | Should -BeLike '*SRV01: SRV01 cannot be reached.*SRV02: SRV02 cannot be reached.*'
        $execution.Status | Should -Be 'Refused'
        $execution.Reason | Should -BeLike 'No server can run this plan now*'
    }

    It 'is run on every server that can, and each says how it went' {
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on SRV01 and SRV02"
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit

        $execution.Status | Should -Be 'Completed'
        $execution.Servers.Status | Should -Be @('Completed', 'Completed')
        $execution.Steps[0].Count | Should -Be 2
    }

    It 'gives the rows of the result as this machine does, with the server of each, and no error when there is none' {
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on SRV01 and SRV02"
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit

        $rows = @($execution.Steps[0].Output)
        $rows.Count | Should -Be 2
        $rows.Server | Should -Be @('SRV01', 'SRV02')
        $rows[0].FullName | Should -Be (Join-Path $servers['SRV01'].Shared 'c.log')
        $rows[0].Length | Should -BeGreaterThan 0
        $execution.Steps[0].Error | Should -BeNullOrEmpty
    }

    It 'asks for the server where the folder is not allowed, and runs where it is once that server is left out' {
        $send = {
            param($Method, $Params)
            $line = @{ id = 1; method = $Method; params = $Params } | ConvertTo-Json -Depth 5 -Compress
            (InModuleScope Lambek -Parameters @{ Line = $line; Audit = $audit } { Invoke-LambekHostRequest -Line $Line -AuditPath $Audit } | ConvertFrom-Json -AsHashtable).result
        }
        $asked = & $send 'ask' @{ text = "list the files in $($servers['SRV01'].Root) on SRV01 and SRV02" }
        $offer = @($asked.steps[0].offers | Where-Object default)[0]
        $plan = & $send 'edit' @{ id = $asked.id; step = 1; name = $offer.name; value = $offer.value; server = $offer.server }
        $simulation = & $send 'simulate' @{ id = $plan.id }
        $execution = & $send 'run' @{ id = $plan.id }

        $asked.status | Should -Be 'NeedsInput'
        $offer.server | Should -Be 'SRV02'
        $plan.status | Should -Be 'Ready'
        $simulation.servers.status | Should -Be @('Ready', 'Dropped')
        $execution.status | Should -Be 'Completed'
        $execution.servers.status | Should -Be @('Completed', 'Dropped')
        Should -Invoke -ModuleName Lambek Start-LambekServerRequest -Times 0 -Exactly -ParameterFilter { $Server.Name -eq 'SRV02' }
        @(Get-LambekAudit -Path $audit | Where-Object Event -EQ 'ServerFailed') | Should -HaveCount 0
    }

    It 'asks which folder of a server that has several, when none is said' {
        $plan = New-LambekPlan 'list the files on SRV01'

        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Questions[0] | Should -Be "On SRV01, which folder? Lambek works in $($servers['SRV01'].Root) and $($servers['SRV01'].Shared) there."
        @($plan.ServerQuestions[0].Offers).label | Should -Be @($servers['SRV01'].Root, $servers['SRV01'].Shared, 'Nothing on SRV01')
    }

    It 'says the server left out in its full answer' {
        $asked = New-LambekPlan "list the files in $($servers['SRV01'].Root) on SRV01 and SRV02"
        $plan = & $module { param($plan) Set-LambekServerParameter -Plan $plan -Server SRV02 -Step 1 -Name Path -Value '' } $asked
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit

        ConvertTo-LambekAnswer -Plan $plan -Simulation $simulation | Should -BeLike '*SRV02: nothing will be done there (left out).*'
    }

    It 'gives each server the script with its own trash, and binds them into the hash of the plan' {
        $plan = New-LambekPlan "delete the .log files in $($servers['SRV01'].Root) on SRV01"

        $plan.ServerScripts['SRV01'][0].Script | Should -BeLike "*$($servers['SRV01'].Trash)*"
        $plan.ServerScripts['SRV01'][0].Script | Should -Not -BeLike "*$((& $module { $script:TrashPath }))*"
    }
}

Describe 'Many servers in one command' {

    BeforeEach {
        $servers = New-Lab -Count 12
        $script:Down = @()
        $script:DownOnRun = @()
        $script:Calls = [System.Collections.Generic.List[string]]::new()
        # Each server of the lab: started at once, its answer given when asked for it
        # (no port of theirs to knock at: they are played here)
        Mock -ModuleName Lambek Get-LambekServerOff { @{} }
        Mock -ModuleName Lambek Start-LambekServerRequest {
            $script:Calls.Add("start $($Server.Name)")
            if ($script:Down -contains $Server.Name) { throw "$($Server.Name) cannot be reached." }
            if ($Request.Mode -eq 'Run' -and $script:DownOnRun -contains $Server.Name) { return [pscustomobject]@{ Server = $Server; Problem = "$($Server.Name) cannot be reached." } }
            $env:LAMBEK_ENDPOINT_CONFIG = $script:Lab[$Server.Name].Config
            try { return [pscustomobject]@{ Server = $Server; Answer = (Invoke-LambekEndpoint -Request ($Request | ConvertTo-Json -Depth 8) | ConvertFrom-Json -AsHashtable) } }
            finally { $env:LAMBEK_ENDPOINT_CONFIG = $null }
        }
        Mock -ModuleName Lambek Receive-LambekServerRequest {
            $script:Calls.Add("receive $($Handle.Server.Name)")
            if ($Handle.PSObject.Properties['Problem']) { throw $Handle.Problem }
            return $Handle.Answer
        }
        $audit = Join-Path $TestDrive "audit-$([guid]::NewGuid()).jsonl"
    }

    It 'asks ten servers at a time, before waiting for any of them, and gives their answers in the order of the inventory' {
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on the lab servers"
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit

        $simulation.Servers.Name | Should -Be @($servers.Keys)
        @($script:Calls)[0..9] | Should -Be @(1..10 | ForEach-Object { 'start SRV{0:d2}' -f $_ })
        @($script:Calls)[10] | Should -BeLike 'receive *'
        $simulation.Steps[0].Count | Should -Be 12
    }

    It 'runs on every server that answers, and says the ones it left out' {
        $script:Down = @('SRV03', 'SRV07')
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on the lab servers"
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit

        $execution.Status | Should -Be 'Completed'
        @($execution.Servers | Where-Object LeftOut).Name | Should -Be @('SRV03', 'SRV07')
        @($execution.Steps[0].Output).Server | Should -Not -Contain 'SRV03'
        @($execution.Steps[0].Output) | Should -HaveCount 10
        $failed = @(Get-LambekAudit -Path $audit -PlanHash $plan.PlanHash | Where-Object Event -EQ 'ServerFailed')
        $failed.Server | Should -Be @('SRV03', 'SRV07')
        $text = ConvertTo-LambekAnswer -Plan $plan -Execution $execution
        $text | Should -BeLike '*SRV03: nothing was done there (it does not answer).*'
        $text | Should -BeLike '*SRV07: nothing was done there (it does not answer).*'
    }

    It 'deletes after a yes on the servers that answered, and never on one left out' {
        $script:Down = @('SRV02')
        $plan = New-LambekPlan "delete the .log files in $($servers['SRV01'].Shared) on SRV01 and SRV02"
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $approval = Approve-LambekPlan -Simulation $simulation -AuditPath $audit
        $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit

        $execution.Status | Should -Be 'Completed'
        @(Get-ChildItem -LiteralPath $servers['SRV01'].Trash -Recurse -File).Name | Should -Be 'c.log'
        @(Get-ChildItem -LiteralPath $servers['SRV02'].Trash -Recurse -File) | Should -HaveCount 0
        @($script:Calls) | Should -Not -Contain 'receive SRV02'
    }

    It 'runs nothing when a server left out before the yes answers again, since the yes was not for it' {
        $script:Down = @('SRV02')
        $plan = New-LambekPlan "delete the .log files in $($servers['SRV01'].Shared) on SRV01 and SRV02"
        $approval = Approve-LambekPlan -Simulation (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit) -AuditPath $audit
        $script:Down = @()
        $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit

        $execution.Status | Should -Be 'Refused'
        $execution.Reason | Should -BeLike 'The servers or their files changed*'
        Test-Path -LiteralPath (Join-Path $servers['SRV01'].Shared 'c.log') | Should -BeTrue
    }

    It 'goes one server after the other for what cannot be undone, and stops at the first failure' {
        $script:DownOnRun = @('SRV01')
        $plan = New-LambekPlan "delete the .log files in $($servers['SRV01'].Shared) on SRV01 and SRV02"
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $approval = Approve-LambekPlan -Simulation $simulation -AuditPath $audit
        $script:Calls.Clear()
        $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit

        $plan.Risk | Should -Be 'high'
        $execution.Status | Should -Be 'Failed'
        ($execution.Servers | Where-Object Name -EQ 'SRV02').Status | Should -Be 'Skipped'
        @($script:Calls | Where-Object { $_ -like '* SRV0[12]' } | Select-Object -Last 2) | Should -Be @('start SRV01', 'receive SRV01')
        Test-Path -LiteralPath (Join-Path $servers['SRV01'].Shared 'c.log') | Should -BeTrue
        ConvertTo-LambekAnswer -Plan $plan -Execution $execution | Should -BeLike '*SRV02: nothing was done there (a server before it failed).*'
    }

    It 'lets a quarter of the servers fail for a change that can be undone, then leaves the others alone' {
        $script:DownOnRun = @('SRV01', 'SRV02', 'SRV03', 'SRV04')
        $plan = New-LambekPlan "copy the .log files in $($servers['SRV01'].Shared) to $($servers['SRV01'].Shared)$($separator)copies on the lab servers"
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $approval = Approve-LambekPlan -Simulation $simulation -AuditPath $audit
        $script:Calls.Clear()
        $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit

        $plan.Risk | Should -Be 'medium'
        $execution.Status | Should -Be 'Failed'
        # (12 servers: 3 may fail, so never more than 4 at once; the fourth failure stops the rest. The first 12 starts
        # are the simulation made again just before the run)
        @($script:Calls | Where-Object { $_ -like 'start *' } | Select-Object -Skip 12).Count | Should -Be 4
        $skipped = @($execution.Servers | Where-Object Status -EQ 'Skipped')
        $skipped.Name | Should -Be @(5..12 | ForEach-Object { 'SRV{0:d2}' -f $_ })
        $skipped[0].Failed | Should -Be 4
        $skipped[0].Of | Should -Be 12
        $skipped[0].Limit | Should -Be 3
        ConvertTo-LambekAnswer -Plan $plan -Execution $execution | Should -BeLike '*SRV05: nothing was done there (stopped: 4 of 12 servers failed).*'
    }

    It 'goes on when no more servers fail than may' {
        $script:DownOnRun = @('SRV02', 'SRV09')
        $plan = New-LambekPlan "copy the .log files in $($servers['SRV01'].Shared) to $($servers['SRV01'].Shared)$($separator)copies on the lab servers"
        $approval = Approve-LambekPlan -Simulation (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit) -AuditPath $audit
        $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit

        @($execution.Servers | Where-Object Status -EQ 'Skipped') | Should -HaveCount 0
        @($execution.Servers | Where-Object Status -EQ 'Completed') | Should -HaveCount 10
    }

    It 'never stops a reading, whatever fails' {
        $script:DownOnRun = @('SRV01', 'SRV02', 'SRV03', 'SRV04', 'SRV05')
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on the lab servers"
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit

        @($execution.Servers | Where-Object Status -EQ 'Skipped') | Should -HaveCount 0
        @($execution.Servers | Where-Object Status -EQ 'Completed') | Should -HaveCount 7
    }

    It 'gives the app how many failed, out of how many, for a server skipped because of them' {
        $skipped = [pscustomobject]@{ Name = 'SRV05'; Status = 'Skipped'; Reason = '4 of 12 servers failed, at most 3 may.'; Steps = @(); LeftOut = $false; Failed = 4; Of = 12; Limit = 3 }
        $rows = @(& $module { param($server) ConvertTo-LambekHostServer -Servers @($server) } $skipped)
        $rows[0].failed | Should -Be 4
        $rows[0].of | Should -Be 12
        $rows[0].limit | Should -Be 3
    }

    It 'gives the app a row for each server, with where it ended and why' {
        $script:Down = @('SRV02')
        $send = {
            param($Method, $Params)
            $line = @{ id = 1; method = $Method; params = $Params } | ConvertTo-Json -Depth 5 -Compress
            (InModuleScope Lambek -Parameters @{ Line = $line; Audit = $audit } { Invoke-LambekHostRequest -Line $Line -AuditPath $Audit } | ConvertFrom-Json -AsHashtable).result
        }
        $plan = & $send 'ask' @{ text = "list the files in $($servers['SRV01'].Shared) on SRV01 and SRV02" }
        $simulation = & $send 'simulate' @{ id = $plan.id }
        $execution = & $send 'run' @{ id = $plan.id }

        $simulation.servers.name | Should -Be @('SRV01', 'SRV02')
        $simulation.servers.status | Should -Be @('Ready', 'Unreachable')
        $simulation.servers[1].reason | Should -BeLike '*cannot be reached*'
        $simulation.servers[0].count | Should -Be 1
        $execution.servers.status | Should -Be @('Completed', 'Unreachable')
        $execution.servers.leftOut | Should -Be @($false, $true)
    }

    It 'says to the app where each server is, as it goes' {
        $script:Down = @('SRV02')
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on SRV01 and SRV02"
        $events = [System.Collections.Generic.List[string]]::new()
        & $module { param($list) $script:ProgressHandler = { param($Stage, $Step, $Percent, $Types, $Server, $State, $Count) if ($Server) { $list.Add("$Stage $Server $State $Count") } }.GetNewClosure() } $events
        try { Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit | Out-Null }
        finally { & $module { $script:ProgressHandler = $null } }

        @($events) | Should -Be @('Simulate SRV01 Waiting -1', 'Simulate SRV02 Waiting -1', 'Simulate SRV01 Working -1', 'Simulate SRV02 Working -1', 'Simulate SRV02 Unreachable 0', 'Simulate SRV01 Ready 1')
    }
}

Describe 'One audit log for every server' {

    BeforeEach {
        $servers = New-Lab
        # (a server can fail when it runs, after a simulation that went well)
        $script:DownOnRun = @()
        # (no port of theirs to knock at: they are played here)
        Mock -ModuleName Lambek Get-LambekServerOff { @{} }
        Mock -ModuleName Lambek Start-LambekServerRequest {
            if ($Request.Mode -eq 'Run' -and $script:DownOnRun -contains $Server.Name) { return [pscustomobject]@{ Server = $Server; Problem = "$($Server.Name) cannot be reached." } }
            $env:LAMBEK_ENDPOINT_CONFIG = $script:Lab[$Server.Name].Config
            try { return [pscustomobject]@{ Server = $Server; Answer = (Invoke-LambekEndpoint -Request ($Request | ConvertTo-Json -Depth 8) | ConvertFrom-Json -AsHashtable) } }
            finally { $env:LAMBEK_ENDPOINT_CONFIG = $null }
        }
        $audit = Join-Path $TestDrive "audit-$([guid]::NewGuid()).jsonl"
    }

    It 'writes what each server simulated and ran, with its server, in the one log of this machine' {
        $plan = New-LambekPlan "delete the .log files in $($servers['SRV01'].Root) on SRV01"
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit
        $approval = Approve-LambekPlan -Simulation $simulation -AuditPath $audit
        Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit | Out-Null
        $both = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on SRV01 and SRV02"
        Invoke-LambekPlan -Plan $both -AuditPath $audit | Out-Null

        $entries = @(Get-LambekAudit -Path $audit -PlanHash $plan.PlanHash)
        $entries.Event | Should -Be @('Simulated', 'Approved', 'StepCompleted', 'Completed')
        $entries.Server | Should -Be @('SRV01', '', 'SRV01', '')
        @(Get-LambekAudit -Path $audit -PlanHash $both.PlanHash | Where-Object Event -EQ 'StepCompleted').Server | Should -Be @('SRV01', 'SRV02')
        $entries = @(Get-LambekAudit -Path $audit)
        $entries.Trusted | Should -Not -Contain $false
        (Test-LambekAudit -Path $audit).IsValid | Should -BeTrue
    }

    It 'keeps only the entries of a server when asked' {
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on SRV01 and SRV02"
        Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit | Out-Null

        @(Get-LambekAudit -Path $audit -Server SRV02).Server | Should -Be @('SRV02')
        @(Get-LambekAudit -Path $audit -Server local) | Should -HaveCount 0
    }

    It 'writes a server that fails while it runs, and the others still say how they went' {
        $script:DownOnRun = @('SRV02')
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on SRV01 and SRV02"
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit

        $execution.Status | Should -Be 'Failed'
        $failed = @(Get-LambekAudit -Path $audit | Where-Object Event -EQ 'ServerFailed')
        $failed.Server | Should -Be 'SRV02'
        $failed.Detail | Should -BeLike 'Unreachable*cannot be reached*'
        (Get-LambekAudit -Path $audit | Where-Object Event -EQ 'StepCompleted').Server | Should -Be 'SRV01'
        (Test-LambekAudit -Path $audit).IsValid | Should -BeTrue
    }

    It 'still checks the entries written before the servers came, and says which ones can no longer be trusted' {
        # An entry as the log wrote them before (no Server), then entries of today after it
        $old = [ordered]@{ Time = '2026-11-01 10:00:00.000 UTC'; Event = 'Simulated'; PlanHash = 'abc'; Step = 0; Action = ''; Detail = 'Ready'; User = 'amin'; Machine = 'PC'; PreviousHash = '' }
        $old.Hash = & $module { param($text) Get-LambekHash -Text $text } ($old | ConvertTo-Json -Compress)
        Set-Content -LiteralPath $audit -Value ($old | ConvertTo-Json -Compress)
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on SRV01"
        Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit | Out-Null
        (Test-LambekAudit -Path $audit).IsValid | Should -BeTrue

        # A server changed by hand on the second line: that line and the ones after it are no longer trusted
        $lines = @(Get-Content -LiteralPath $audit)
        $lines[1] = $lines[1] -replace '"Server":"SRV01"', '"Server":"SRV02"'
        Set-Content -LiteralPath $audit -Value $lines
        (Test-LambekAudit -Path $audit).BrokenAt | Should -Be 2
        (Get-LambekAudit -Path $audit).Trusted | Should -Be @($true, $false)
    }

    It 'keeps the entries of a time, and the last ones' {
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on SRV01 and SRV02"
        Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit | Out-Null
        Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit | Out-Null

        @(Get-LambekAudit -Path $audit -Last 1).Line | Should -Be 4
        @(Get-LambekAudit -Path $audit -Since ([datetime]::UtcNow.AddMinutes(1))) | Should -HaveCount 0
        @(Get-LambekAudit -Path $audit -Since ([datetime]::UtcNow.AddMinutes(-5))) | Should -HaveCount 4
    }
}

Describe 'Send-LambekSshRequest' {

    BeforeAll {
        # A fake ssh: keeps the arguments and the request it got, and answers what the test wrote in answer.txt
        $fake = Join-Path $TestDrive 'fakessh'
        New-Item -ItemType Directory -Path $fake -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $fake 'fake.ps1') -Value @'
$folder = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Content -LiteralPath (Join-Path $folder 'arguments.txt') -Value $args
Set-Content -LiteralPath (Join-Path $folder 'request.txt') -Value ([Console]::In.ReadToEnd()) -NoNewline
$errorText = Join-Path $folder 'error.txt'
if (Test-Path -LiteralPath $errorText) { [Console]::Error.WriteLine((Get-Content -LiteralPath $errorText -Raw).Trim()); exit 255 }
$sleep = Join-Path $folder 'sleep.txt'
if (Test-Path -LiteralPath $sleep) { Start-Sleep -Seconds ([int] (Get-Content -LiteralPath $sleep -Raw)) }
Get-Content -LiteralPath (Join-Path $folder 'answer.txt')
'@
        if ($IsWindows) {
            Set-Content -LiteralPath (Join-Path $fake 'ssh.cmd') -Value '@pwsh -NoProfile -File "%~dp0fake.ps1" %*'
        }
        else {
            Set-Content -LiteralPath (Join-Path $fake 'ssh') -Value "#!/bin/sh`nexec pwsh -NoProfile -File `"`$(dirname `"`$0`")/fake.ps1`" `"`$@`""
            & chmod +x (Join-Path $fake 'ssh')
        }
        $pathBefore = $env:PATH
        $env:PATH = $fake + [IO.Path]::PathSeparator + $env:PATH
        $server = [pscustomobject]@{ Name = 'LNX01'; Address = 'localhost'; Port = 2222; Transport = 'SSH'; User = 'lambek' }
    }

    AfterAll { $env:PATH = $pathBefore }

    BeforeEach { Remove-Item -LiteralPath (Join-Path $fake 'error.txt') -ErrorAction SilentlyContinue }

    It 'sends the request on standard input, never as a command, and never asks for a password' {
        Set-Content -LiteralPath (Join-Path $fake 'answer.txt') -Value @('a line before', '{"Status":"Ready","Steps":[]}')

        $answer = InModuleScope Lambek -Parameters @{ Server = $server } { Send-LambekServerRequest -Server $Server -Request @{ Mode = 'Simulate'; Steps = @() } }

        $answer['Status'] | Should -Be 'Ready'
        Get-Content -LiteralPath (Join-Path $fake 'request.txt') -Raw | Should -Match '"Mode":"Simulate"'
        $arguments = @(Get-Content -LiteralPath (Join-Path $fake 'arguments.txt'))
        $arguments | Should -Contain 'BatchMode=yes'
        $arguments | Should -Contain 'StrictHostKeyChecking=accept-new'
        $arguments | Should -Contain '-T'
        $arguments[$arguments.IndexOf('-p') + 1] | Should -Be '2222'
        $arguments[$arguments.IndexOf('-l') + 1] | Should -Be 'lambek'
        $arguments[-1] | Should -Be 'localhost'
    }

    It 'stops waiting for a server that does not answer in time' {
        Set-Content -LiteralPath (Join-Path $fake 'answer.txt') -Value '{"Status":"Ready","Steps":[]}'
        Set-Content -LiteralPath (Join-Path $fake 'sleep.txt') -Value '30'
        try {
            $took = Measure-Command {
                { InModuleScope Lambek -Parameters @{ Server = $server } {
                        $handle = Start-LambekServerRequest -Server $Server -Request @{ Mode = 'Simulate'; Steps = @() } -Seconds 3
                        while ($null -eq (Receive-LambekServerRequest -Handle $handle)) { Start-Sleep -Milliseconds 50 }
                    } } | Should -Throw '*LNX01 did not answer in time.*'
            }
            $took.TotalSeconds | Should -BeLessThan 15
        }
        finally { Remove-Item -LiteralPath (Join-Path $fake 'sleep.txt') -ErrorAction SilentlyContinue }
    }

    It 'gives what ssh said when the server does not answer' {
        Set-Content -LiteralPath (Join-Path $fake 'error.txt') -Value 'lambek@localhost: Permission denied (publickey).'

        { InModuleScope Lambek -Parameters @{ Server = $server } { Send-LambekServerRequest -Server $Server -Request @{ Mode = 'Simulate'; Steps = @() } } } |
            Should -Throw '*LNX01: lambek@localhost: Permission denied (publickey).*'
    }

    It 'says the server is not set up when its key is refused' {
        Set-Content -LiteralPath (Join-Path $fake 'error.txt') -Value 'lambek@localhost: Permission denied (publickey).'

        $state = InModuleScope Lambek -Parameters @{ Server = $server } { Test-LambekServer -Server $Server }

        $state.Status | Should -Be 'NotPrepared'
    }
}
