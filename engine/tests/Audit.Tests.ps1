BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    foreach ($pack in 'files', 'audit') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$pack" | Out-Null }

    $module = Get-Module Lambek
    $saved = & $module { $script:Inventory.Path }
    $inventory = Join-Path $TestDrive 'servers.psd1'
    Copy-Item -LiteralPath "$PSScriptRoot/../../servers.example.psd1" -Destination $inventory
    & $module { param($path) $script:Inventory.Path = $path } $inventory

    # A log with a run on LNX01 and one on this machine, as Lambek writes them
    function New-Log {
        $path = Join-Path $TestDrive "audit-$([guid]::NewGuid().ToString('N')).jsonl"
        & $module {
            param($path)
            Write-LambekAudit -Path $path -EventName Simulated -PlanHash 'p1' -Server 'LNX01' -Detail '2 item(s)'
            Write-LambekAudit -Path $path -EventName Approved -PlanHash 'p1' -Detail 'risk high'
            Write-LambekAudit -Path $path -EventName StepCompleted -PlanHash 'p1' -Step 1 -Action 'files.delete' -Server 'LNX01' -Detail '2 item(s)'
            Write-LambekAudit -Path $path -EventName Completed -PlanHash 'p1' -Detail 'LNX01 Completed'
            Write-LambekAudit -Path $path -EventName StepCompleted -PlanHash 'p2' -Step 1 -Action 'files.list' -Detail '3 item(s), checked'
            Write-LambekAudit -Path $path -EventName Completed -PlanHash 'p2'
        } $path
        return $path
    }
}

AfterAll {
    & $module { param($path) $script:Inventory.Path = $path } $saved
}

Describe 'Reading the audit log from the chat' {

    It 'says the plan back with no condition of the pack left in it: "<Text>"' -ForEach @(
        @{ Text = 'show the audit log'; Said = 'show the audit log' }
        @{ Text = 'show the last 5 entries of the audit log'; Said = 'show the last 5 entries of the audit log' }
        @{ Text = "affiche le journal d'audit"; Said = "afficher le journal d'audit" }
    ) {
        $hosted = & $module { param($p) ConvertTo-LambekHostPlan -Id 'p' -Plan $p } (New-LambekPlan -Text $Text -NoRecall)
        $hosted.sentences[0] | Should -BeExactly $Said
    }

    It 'reads "<Text>" as reading its own audit log, which changes nothing' -ForEach @(
        @{ Text = "affiche le journal d'audit" }
        @{ Text = 'affiche ton journal' }
        @{ Text = 'affiche le journal de Lambek' }
        @{ Text = 'show the audit log' }
        @{ Text = 'show your log' }
    ) {
        $plan = New-LambekPlan $Text

        $plan.Status | Should -Be 'Ready'
        $plan.Risk | Should -Be 'low'
        $plan.Steps[0].Action | Should -Be 'audit.show'
        $plan.Steps[0].Script | Should -BeLike '*Get-LambekAudit*'
    }

    It 'asks which log for "<Text>", and offers its own log or log files, never showing its own on a guess' -ForEach @(
        @{ Text = 'affiche le journal' }
        @{ Text = 'show the log' }
        @{ Text = 'montre le journal des événements Windows' }
        @{ Text = 'affiche mon journal intime' }
        @{ Text = 'montre ton journal intime' }
        @{ Text = 'show the nginx log' }
        @{ Text = 'affiche le journal de LNX01' }
    ) {
        $plan = New-LambekPlan $Text

        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Parameters.Contains('Log') | Should -BeFalse
        $plan.Steps[0].Questions | Should -Contain $(if ($Text -like 'show*') { 'Which log?' } else { 'Quel journal ?' })
        $offers = (& $module { param($plan) ConvertTo-LambekHostPlan -Id 'x' -Plan $plan } $plan).steps[0].offers
        $offers.value | Should -Contain 'lambek'
        @($offers | Where-Object { $_.default }).value | Should -Be 'lambek'
        # (the log files of a folder, written in the box to say which folder; the system log, sent at once, on the
        # servers the request named)
        @($offers | Where-Object { $_.say -and -not $_.send }).say | Should -BeLike '*.log*'
        $system = @($offers | Where-Object { $_.send })[0]
        $system.say | Should -BeLike $(if ($Text -like 'show*') { 'show the errors of the system log*' } else { 'affiche les erreurs du journal système*' })
        if ($Text -like '*LNX01') { $system.say | Should -BeLike '* sur LNX01' }
    }

    It 'shows its own log once it is chosen, or once the reply says it' {
        $plan = New-LambekPlan 'affiche le journal'

        (Set-LambekPlanParameter -Plan $plan -Step 1 -Name Log -Value lambek).Status | Should -Be 'Ready'
        $reply = Resolve-LambekFollowUp -Text "le journal d'audit" -Plan $plan
        $reply.Plan.Status | Should -Be 'Ready'
        $reply.Plan.Steps[0].Parameters['Log'] | Should -Be 'lambek'
    }

    It 'still reads files as files' {
        (New-LambekPlan 'affiche les fichiers dans C:\Temp').Steps[0].Action | Should -Be 'files.list'
    }

    It 'keeps the number of lines asked for, and the time' {
        (New-LambekPlan "montre les 5 dernières lignes du journal d'audit").Steps[0].Parameters['Count'] | Should -Be 5
        (New-LambekPlan "affiche le journal d'audit depuis 3 jours").Steps[0].Parameters['NewerThan'] | Should -Be ([timespan]::FromDays(3))
    }

    It 'reads the log of a server here, where the log is, and sends nothing to the server' {
        Mock -ModuleName Lambek Start-LambekServerRequest { throw 'nothing may be sent' }
        $plan = New-LambekPlan "affiche le journal d'audit de LNX01"

        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Parameters['Server'] | Should -Be 'LNX01'
        $plan.Steps[0].Script | Should -BeLike "*-Server 'LNX01'*"
        @(& $module { param($plan) Get-LambekPlanTarget -Plan $plan } $plan) | Should -HaveCount 0

        $log = New-Log
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $log
        $execution.Status | Should -Be 'Completed'
        @($execution.Steps[0].Output).Server | Should -Be @('LNX01', 'LNX01')
        @($execution.Steps[0].Output).Event | Should -Be @('Simulated', 'StepCompleted')
        Should -Invoke -ModuleName Lambek Start-LambekServerRequest -Times 0 -Exactly
    }

    It 'reads the log of a group of servers' {
        $plan = New-LambekPlan 'show the audit log of the linux servers'

        $plan.Steps[0].Parameters['Server'] | Should -Be 'LNX01'
    }

    It 'gives the last lines, says which can be trusted, and writes in the log that it was read' {
        $log = New-Log
        $plan = New-LambekPlan 'list the last 2 entries of the audit log'
        $execution = Invoke-LambekPlan -Plan $plan -AuditPath $log

        $rows = @($execution.Steps[0].Output)
        $rows.Count | Should -Be 2
        $rows.Plan | Should -Be @('p2', 'p2')
        $rows.Trusted | Should -Not -Contain $false
        (Get-LambekAudit -Path $log -Last 2).Detail | Should -Contain '2 entry(ies) read'
        (Test-LambekAudit -Path $log).IsValid | Should -BeTrue
    }
}

Describe 'Get-LambekAudit' {

    BeforeAll {
        # A log as Lambek writes it: a run on LNX01 that went well, a run on WIN01 and LNX01 where LNX01 could not be
        # reached, and a run on this machine; the first line is two days old
        function New-ChainLog {
            $path = Join-Path $TestDrive "audit-$([guid]::NewGuid().ToString('N')).jsonl"
            & $module {
                param($path)
                $old = [ordered]@{ Time = [datetime]::UtcNow.AddDays(-2).ToString('yyyy-MM-dd HH:mm:ss.fff') + ' UTC'; Event = 'Simulated'; PlanHash = 'p0'; Step = 0; Action = ''; Server = ''; Detail = 'Ready'; User = 'amin'; Machine = 'PC'; PreviousHash = '' }
                $old.Hash = Get-LambekHash -Text ($old | ConvertTo-Json -Compress)
                Set-Content -LiteralPath $path -Value ($old | ConvertTo-Json -Compress)
                Write-LambekAudit -Path $path -EventName Simulated -PlanHash 'p1' -Server 'LNX01' -Detail '2 item(s)'
                Write-LambekAudit -Path $path -EventName Approved -PlanHash 'p1' -Detail 'risk high'
                Write-LambekAudit -Path $path -EventName StepCompleted -PlanHash 'p1' -Step 1 -Action 'files.delete' -Server 'LNX01' -Detail '2 item(s)'
                Write-LambekAudit -Path $path -EventName Completed -PlanHash 'p1' -Detail 'LNX01 Completed'
                Write-LambekAudit -Path $path -EventName StepCompleted -PlanHash 'p2' -Step 1 -Action 'files.list' -Server 'WIN01' -Detail '3 item(s)'
                Write-LambekAudit -Path $path -EventName ServerFailed -PlanHash 'p2' -Server 'LNX01' -Detail 'Unreachable LNX01 cannot be reached.'
                Write-LambekAudit -Path $path -EventName Failed -PlanHash 'p2' -Detail 'WIN01 Completed, LNX01 Unreachable'
                Write-LambekAudit -Path $path -EventName StepCompleted -PlanHash 'p3' -Step 1 -Action 'files.copy' -Detail '4 item(s), checked'
            } $path
            return $path
        }
    }

    It 'reads every line with its place, newest last, each vouched for by the chain' {
        $log = New-ChainLog
        $entries = @(Get-LambekAudit -Path $log)

        $entries.Count | Should -Be 9
        $entries[1].Server | Should -Be 'LNX01'
        $entries[2].Server | Should -Be ''
        $entries.Line | Should -Be (1..9)
        $entries.Trusted | Should -Not -Contain $false
    }

    It 'keeps a server, this machine, a plan, a time and the last lines' {
        $log = New-ChainLog

        @(Get-LambekAudit -Path $log -Server LNX01).Event | Should -Be @('Simulated', 'StepCompleted', 'ServerFailed')
        @(Get-LambekAudit -Path $log -Server local).PlanHash | Should -Be @('p0', 'p1', 'p1', 'p2', 'p3')
        @(Get-LambekAudit -Path $log -PlanHash p2) | Should -HaveCount 3
        @(Get-LambekAudit -Path $log -Since ([datetime]::UtcNow.AddDays(-1))) | Should -HaveCount 8
        @(Get-LambekAudit -Path $log -Last 2).Line | Should -Be @(8, 9)
    }

    It 'says from which line the chain no longer vouches, after a line was changed by hand' {
        $log = New-ChainLog
        $lines = @(Get-Content -LiteralPath $log)
        $lines[5] = $lines[5] -replace '3 item\(s\)', '30 item(s)'
        Set-Content -LiteralPath $log -Value $lines

        (Test-LambekAudit -Path $log).BrokenAt | Should -Be 6
        @(Get-LambekAudit -Path $log).Trusted | Should -Be @($true, $true, $true, $true, $true, $false, $false, $false, $false)
    }

    It 'takes a line that is no longer JSON as the place where the chain breaks' {
        $log = New-ChainLog
        Add-Content -LiteralPath $log -Value '{ not json'

        (Test-LambekAudit -Path $log).BrokenAt | Should -Be 10
    }
}
