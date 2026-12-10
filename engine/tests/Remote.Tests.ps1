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
        $lab = Join-Path $TestDrive ([guid]::NewGuid().ToString('N').Substring(0, 8))
        # (a folder both servers may work in, as a share would be)
        $shared = Join-Path $lab 'shared'
        New-Item -ItemType Directory -Path $shared -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $shared 'c.log') -Value 'c'
        $servers = [ordered]@{}
        foreach ($name in 'SRV01', 'SRV02') {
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
        Mock -ModuleName Lambek Send-LambekServerRequest {
            if ($script:Down -contains $Server.Name) { throw "$($Server.Name) cannot be reached." }
            $env:LAMBEK_ENDPOINT_CONFIG = $script:Lab[$Server.Name].Config
            try { return (Invoke-LambekEndpoint -Request ($Request | ConvertTo-Json -Depth 8) | ConvertFrom-Json -AsHashtable) }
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
        Should -Invoke -ModuleName Lambek Send-LambekServerRequest -Times 1 -Exactly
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
        Get-Content -LiteralPath $audit -Raw | Should -BeLike '*SRV01: 1 item(s)*'
    }

    It 'runs nothing when the files changed on a server after the yes' {
        $plan = New-LambekPlan "delete the .log files in $($servers['SRV01'].Root) on SRV01"
        $approval = Approve-LambekPlan -Simulation (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit) -AuditPath $audit
        Set-Content -LiteralPath (Join-Path $servers['SRV01'].Root 'new.log') -Value 'new'
        $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit

        $execution.Status | Should -Be 'Refused'
        Test-Path -LiteralPath (Join-Path $servers['SRV01'].Root 'a.log') | Should -BeTrue
    }

    It 'says which server cannot be reached, and still what the others would do' {
        $script:Down = @('SRV02')
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on the lab servers"
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit

        $plan.Targets.Name | Should -Be @('SRV01', 'SRV02')
        $simulation.Status | Should -Be 'Failed'
        ($simulation.Servers | Where-Object Name -EQ 'SRV02').Status | Should -Be 'Unreachable'
        $simulation.Steps[0].Affected | Should -Contain "SRV01: $(Join-Path $servers['SRV01'].Shared 'c.log')"
        $simulation.Steps[0].Message | Should -BeLike '*SRV02: SRV02 cannot be reached.*'
    }

    It 'is run on every server that can, and each says how it went' {
        $plan = New-LambekPlan "list the files in $($servers['SRV01'].Shared) on SRV01 and SRV02"
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit

        $execution.Status | Should -Be 'Completed'
        $execution.Servers.Status | Should -Be @('Completed', 'Completed')
        $execution.Steps[0].Count | Should -Be 2
    }

    It 'gives each server the script with its own trash, and binds them into the hash of the plan' {
        $plan = New-LambekPlan "delete the .log files in $($servers['SRV01'].Root) on SRV01"

        $plan.ServerScripts['SRV01'][0].Script | Should -BeLike "*$($servers['SRV01'].Trash)*"
        $plan.ServerScripts['SRV01'][0].Script | Should -Not -BeLike "*$((& $module { $script:TrashPath }))*"
    }
}
