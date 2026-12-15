BeforeAll {
    $root = Join-Path $PSScriptRoot '../..'
    Import-Module (Join-Path $root 'engine/Lambek/Lambek.psd1') -Force

    # What a module says about its commands, and what was seen on a throwaway object
    $commands = @(foreach ($name in 'Get', 'Enable', 'Disable', 'Start', 'Stop', 'Export', 'Unregister') {
            [pscustomobject]@{ Name = "$name-ScheduledTask"; Verb = $name; Noun = 'ScheduledTask'; WhatIf = $name -eq 'Unregister'; Parameters = @([pscustomobject]@{ Name = 'TaskName'; Type = 'String'; Mandatory = $name -ne 'Get' }) }
        })
    $rows = @(
        'Disable Ready Disabled', 'Disable Disabled Disabled', 'Start Disabled Disabled refused', 'Enable Disabled Ready',
        'Enable Ready Ready', 'Start Ready Running', 'Stop Running Ready', 'Stop Ready Ready')
    $observed = @(foreach ($row in $rows) {
            $verb, $before, $after, $refused = $row -split ' '
            [pscustomobject]@{ Command = "$verb-ScheduledTask"; Before = $before; After = $after; Error = $refused }
        })
    $commands | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $TestDrive 'commands.json')
    $observed | ConvertTo-Json | Set-Content (Join-Path $TestDrive 'observed.json')
    $script:pack = Join-Path $TestDrive 'tasks'
    & (Join-Path $root 'tools/New-LambekPack.ps1') -Commands (Join-Path $TestDrive 'commands.json') -Observed (Join-Path $TestDrive 'observed.json') -Name tasks -Type u -OutDirectory $pack

    # A module that stands for ScheduledTasks: its tasks are in one file
    $fake = Join-Path $TestDrive 'modules/ScheduledTasks'
    $null = New-Item -ItemType Directory -Path $fake -Force
    @'
function Read-Fake { @(Get-Content -LiteralPath $env:LAMBEK_FAKE_TASKS -Raw | ConvertFrom-Json) }
function Set-Fake($Name, $State) {
    $all = Read-Fake
    foreach ($task in $all) { if ($task.TaskName -eq $Name) { $task.State = $State } }
    ConvertTo-Json -InputObject @($all) | Set-Content -LiteralPath $env:LAMBEK_FAKE_TASKS
}
function Get-ScheduledTask { [CmdletBinding()] param() Read-Fake }
function Enable-ScheduledTask { [CmdletBinding()] param($TaskName, $TaskPath) Set-Fake $TaskName 'Ready' }
function Disable-ScheduledTask { [CmdletBinding()] param($TaskName, $TaskPath) Set-Fake $TaskName 'Disabled' }
function Start-ScheduledTask { [CmdletBinding()] param($TaskName, $TaskPath) Set-Fake $TaskName 'Running' }
function Stop-ScheduledTask { [CmdletBinding()] param($TaskName, $TaskPath) Set-Fake $TaskName 'Ready' }
function Export-ScheduledTask { [CmdletBinding()] param($TaskName, $TaskPath) "<Task>$TaskName</Task>" }
function Unregister-ScheduledTask { [CmdletBinding(SupportsShouldProcess)] param($TaskName, $TaskPath) }
'@ | Set-Content (Join-Path $fake 'ScheduledTasks.psm1')
    $script:oldPath = $env:PSModulePath
    $env:PSModulePath = (Join-Path $TestDrive 'modules') + [System.IO.Path]::PathSeparator + $env:PSModulePath
    $env:LAMBEK_FAKE_TASKS = Join-Path $TestDrive 'state.json'

    foreach ($name in 'files', 'code', 'audit', 'system') { $null = Import-LambekPack -Path (Join-Path $root "dsl/$name") }
    $null = Import-LambekPack -Path $pack
    $script:audit = Join-Path $TestDrive 'audit.jsonl'

    function Get-Plan([string] $Text) { New-LambekPlan -Text $Text }
}

AfterAll {
    $env:PSModulePath = $oldPath
    $env:LAMBEK_FAKE_TASKS = $null
}

Describe 'a pack made from a module' {
    BeforeEach {
        '[{"TaskName":"Backup","TaskPath":"\\","State":"Ready"},{"TaskName":"Old","TaskPath":"\\","State":"Disabled"}]' | Set-Content $env:LAMBEK_FAKE_TASKS
    }

    It 'takes no command that was neither observed nor able to say what it would do' {
        $data = Get-Content (Join-Path $pack 'pack.json') -Raw | ConvertFrom-Json
        @($data.Actions.Id) | Should -Be 'tasks.list', 'tasks.disable', 'tasks.enable', 'tasks.start', 'tasks.stop', 'tasks.unregister'
    }

    It 'gives each change the risk its observations earn' {
        $data = Get-Content (Join-Path $pack 'pack.json') -Raw | ConvertFrom-Json
        $risk = @{}
        foreach ($action in $data.Actions) { $risk[$action.Id] = $action.Risk }
        $risk['tasks.list'] | Should -Be 'low'
        foreach ($id in 'disable', 'enable', 'start', 'stop') { $risk["tasks.$id"] | Should -Be 'medium' }
        $risk['tasks.unregister'] | Should -Be 'high'
    }

    It 'says for reading the words other packs use, and for a change the verb of its command' {
        $data = Get-Content (Join-Path $pack 'pack.json') -Raw | ConvertFrom-Json
        @($data.Actions | Where-Object Id -EQ 'tasks.list').Verbs | Should -Contain 'show'
        @($data.Actions | Where-Object Id -EQ 'tasks.list').Verbs | Should -Contain 'list'
        # (files.create is low risk, but it writes: its word is not a word for reading)
        @($data.Actions | Where-Object Id -EQ 'tasks.list').Verbs | Should -Not -Contain 'create'
        @($data.Actions | Where-Object Id -EQ 'tasks.disable').Verbs | Should -Be @('disable')
    }

    It 'gives the same files twice' {
        $again = Join-Path $TestDrive 'again'
        & (Join-Path $root 'tools/New-LambekPack.ps1') -Commands (Join-Path $TestDrive 'commands.json') -Observed (Join-Path $TestDrive 'observed.json') -Name tasks -Type u -OutDirectory $again
        foreach ($file in 'pack.json', 'LambekScheduledTask.psm1') {
            Get-Content (Join-Path $again $file) -Raw | Should -BeExactly (Get-Content (Join-Path $pack $file) -Raw)
        }
    }

    It 'shows the folder of a task only where two tasks have the same name' {
        $module = Import-Module (Join-Path $pack 'LambekScheduledTask.psm1') -Force -PassThru
        try {
            $one = [pscustomobject]@{ Name = 'Backup'; Status = 'Ready'; Id = '\\' }
            $two = [pscustomobject]@{ Name = 'Old'; Status = 'Disabled'; Id = '\\Vendor\\' }
            $same = [pscustomobject]@{ Name = 'Backup'; Status = 'Ready'; Id = '\\Vendor\\' }
            $alone = @(& $module { param($a, $b) @($a, $b) | Select-LambekScheduledTask } $one $two)
            $alone.Count | Should -Be 2
            $alone[0].PSObject.Properties.Name | Should -Be @('Name', 'Status')
            $both = @(& $module { param($a, $b) @($a, $b) | Select-LambekScheduledTask } $one $same)
            $both[1].Id | Should -Be '\\Vendor\\'
        }
        finally { Remove-Module $module -Force }
    }

    It 'reads "<Text>" as <Action>' -ForEach @(
        @{ Text = 'show the scheduled tasks'; Action = 'tasks.list' }
        @{ Text = 'list the disabled scheduled tasks'; Action = 'tasks.list' }
        @{ Text = 'disable the scheduled task Backup'; Action = 'tasks.disable' }
        @{ Text = 'enable the scheduled task Old'; Action = 'tasks.enable' }
        @{ Text = 'start the scheduled task Backup'; Action = 'tasks.start' }
        @{ Text = 'stop the scheduled task Backup'; Action = 'tasks.stop' }
        @{ Text = 'unregister the scheduled task Backup'; Action = 'tasks.unregister' }
        @{ Text = 'start the task Old'; Action = 'tasks.start' }
        @{ Text = 'stop the nginx service'; Action = 'system.service-stop' }
    ) {
        $plan = Get-Plan $Text
        $plan.Steps[0].Action | Should -Be $Action
        $plan.Status | Should -Be 'Ready'
    }

    It 'says what a change would do, changes nothing, then does it' -Skip:$IsWindows {
        $plan = Get-Plan 'disable the scheduled task Backup'
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate
        $simulation.Status | Should -Be 'Ready'
        (Get-Content $env:LAMBEK_FAKE_TASKS -Raw | ConvertFrom-Json)[0].State | Should -Be 'Ready'
        $run = $plan | Invoke-LambekPlan -Approval ($simulation | Approve-LambekPlan -AuditPath $audit) -AuditPath $audit
        $run.Status | Should -Be 'Completed'
        (Get-Content $env:LAMBEK_FAKE_TASKS -Raw | ConvertFrom-Json)[0].State | Should -Be 'Disabled'
    }

    It 'refuses in the preview what the system was seen to refuse' -Skip:$IsWindows {
        $simulation = Invoke-LambekPlan -Plan (Get-Plan 'start the scheduled task Old') -Simulate
        $simulation.Status | Should -Be 'Failed'
        $simulation.Steps[0].Message | Should -Match 'refuses to start'
    }

    It 'refuses when the state changed since the preview' -Skip:$IsWindows {
        $plan = Get-Plan 'disable the scheduled task Backup'
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate
        $approval = $simulation | Approve-LambekPlan -AuditPath $audit
        '[{"TaskName":"Backup","TaskPath":"\\","State":"Running"}]' | Set-Content $env:LAMBEK_FAKE_TASKS
        $run = $plan | Invoke-LambekPlan -Approval $approval -AuditPath $audit -ErrorAction SilentlyContinue
        $run.Status | Should -Not -Be 'Completed'
        (Get-Content $env:LAMBEK_FAKE_TASKS -Raw | ConvertFrom-Json)[0].State | Should -Be 'Running'
    }

    It 'writes a copy before it removes a task' -Skip:$IsWindows {
        $old = $env:LOCALAPPDATA
        $env:LOCALAPPDATA = Join-Path $TestDrive 'local'
        try {
            $plan = Get-Plan 'unregister the scheduled task Backup'
            $simulation = Invoke-LambekPlan -Plan $plan -Simulate
            $approval = $simulation | Approve-LambekPlan -AuditPath $audit -Confirmation "$($simulation.ConfirmationCode)"
            $run = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit
            $run.Status | Should -Be 'Completed'
            @(Get-ChildItem (Join-Path $TestDrive 'local/Lambek/removed') -Filter 'Backup-*.xml').Count | Should -Be 1
        }
        finally { $env:LOCALAPPDATA = $old }
    }
}
