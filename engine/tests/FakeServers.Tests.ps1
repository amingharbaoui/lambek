# Fake servers, reached through the real code of Lambek: only the network is stood in for. Each fake server has its
# own behaviour: one works (the real endpoint, with its own folders), one is off, one is too slow, one answers an
# error, nothing, or something that is not JSON, one fails in the middle of a run.
#   Windows servers (tests run on Windows): New-PSSession gives a local runspace instead of a session on another
#   machine, and Remove-PSSession only notes that it was closed. The session options, the one JEA command with the
#   request as its parameter, the wait with a deadline, the errors and closing the session are the real ones.
#   Linux servers (tests run elsewhere): a fake ssh program comes first on the PATH and plays the server named in its
#   last argument. The arguments, the request on standard input, the deadline and what ssh says are the real ones.
# Each kind of server is tested on the system whose paths it uses, as the CI runs on Windows and on Ubuntu.

BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-LambekPack -Path "$PSScriptRoot/../../dsl/files" | Out-Null

    $module = Get-Module Lambek
    $saved = & $module { $script:Inventory.Path }
    $endpoint = (Resolve-Path "$PSScriptRoot/../../endpoint/LambekEndpoint/LambekEndpoint.psd1").Path
    $separator = [IO.Path]::DirectorySeparatorChar

    # What a fake server does with a request ($Request is the JSON, $asked the same read, $Config the server's own
    # settings). "Works" is the real endpoint of a server; "Error" is how each transport says one
    $behaviours = @{
        Works      = 'Invoke-RealLambekEndpoint -Request $Request -ConfigPath $Config'
        Slow       = 'Start-Sleep -Seconds 30'
        Error      = $(if ($IsWindows) { 'Write-Error ''Access is denied.''' } else { '[Console]::Error.WriteLine(''Access is denied.''); exit 1' })
        Silent     = ''
        NotJson    = '''<html>502 Bad Gateway</html>'''
        FailsOnRun = 'if ($asked.Mode -eq ''Run'') { ''{"Status":"Failed","Reason":"There is not enough space on the disk.","Fingerprint":"","Steps":[]}'' } else { Invoke-RealLambekEndpoint -Request $Request -ConfigPath $Config }'
    }

    # The fake ssh, for Linux servers: it plays the server whose folder has the name of its last argument (the
    # address), with that server's behaviour; with no folder, it says what ssh says of a machine that is off
    $sshFolder = Join-Path $TestDrive 'fakessh'
    New-Item -ItemType Directory -Path $sshFolder -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $sshFolder 'fake.ps1') -Value @"
`$server = Join-Path '$sshFolder' `$args[-1]
if (-not (Test-Path -LiteralPath `$server)) { [Console]::Error.WriteLine("ssh: connect to host `$(`$args[-1]) port 22: Connection refused"); exit 255 }
Import-Module '$endpoint' -Prefix Real
`$Config = Get-Content -LiteralPath (Join-Path `$server 'config.txt') -Raw
`$Request = [Console]::In.ReadToEnd()
`$asked = `$Request | ConvertFrom-Json -AsHashtable
. (Join-Path `$server 'behaviour.ps1')
"@
    if ($IsWindows) {
        Set-Content -LiteralPath (Join-Path $sshFolder 'ssh.cmd') -Value '@pwsh -NoProfile -File "%~dp0fake.ps1" %*'
    }
    else {
        Set-Content -LiteralPath (Join-Path $sshFolder 'ssh') -Value "#!/bin/sh`nexec pwsh -NoProfile -File `"`$(dirname `"`$0`")/fake.ps1`" `"`$@`""
        & chmod +x (Join-Path $sshFolder 'ssh')
    }
    $pathBefore = $env:PATH
    $env:PATH = $sshFolder + [IO.Path]::PathSeparator + $env:PATH

    # Servers of this machine's kind, each with its folder and its trash in the test folder, and a fake server for
    # each (Off: no fake server, so reaching it fails as with a machine that is off)
    function New-FakeLab {
        param([string] $Transport, [string[]] $Behaviour)
        $lab = Join-Path $TestDrive ([guid]::NewGuid().ToString('N').Substring(0, 8))
        $shared = Join-Path $lab 'shared'
        New-Item -ItemType Directory -Path $shared -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $shared 'c.log') -Value 'c'
        $entries = [System.Collections.Generic.List[string]]::new()
        for ($i = 0; $i -lt $Behaviour.Count; $i++) {
            $name = 'SRV{0:d2}' -f ($i + 1)
            $trash = Join-Path $lab "$name-trash"
            New-Item -ItemType Directory -Path $trash -Force | Out-Null
            $config = Join-Path $lab "$name.psd1"
            Set-Content -LiteralPath $config -Value "@{ Roots = '$shared'; Trash = '$trash' }"
            $address = "$($name.ToLowerInvariant()).lab"
            $entries.Add("$name = @{ Address = '$address'; Transport = '$Transport'; Groups = 'lab'; Roots = '$shared'; Trash = '$trash' }")
            if ($Behaviour[$i] -eq 'Off') { continue }
            if ($Transport -eq 'WinRM') { New-FakeServer -Address $address -Config $config -Body $behaviours[$Behaviour[$i]] }
            else {
                $folder = Join-Path $sshFolder $address
                New-Item -ItemType Directory -Path $folder -Force | Out-Null
                Set-Content -LiteralPath (Join-Path $folder 'config.txt') -Value $config -NoNewline
                Set-Content -LiteralPath (Join-Path $folder 'behaviour.ps1') -Value $behaviours[$Behaviour[$i]]
            }
        }
        $inventory = Join-Path $lab 'servers.psd1'
        Set-Content -LiteralPath $inventory -Value "@{`n$($entries -join "`n")`n}"
        & $module { param($path) $script:Inventory.Path = $path } $inventory
        return $shared
    }

    # A fake server: a runspace of its own, with the real endpoint module under another name and the one command a
    # JEA session allows, Invoke-LambekEndpoint, doing what this server does
    function New-FakeServer {
        param([string] $Address, [string] $Config, [string] $Body)
        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.Open()
        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        $setup = @"
Import-Module '$endpoint' -Prefix Real
`$global:Config = '$Config'
function global:Invoke-LambekEndpoint {
    param([string] `$Request)
    `$Config = `$global:Config
    `$asked = `$Request | ConvertFrom-Json -AsHashtable
    $Body
}
"@
        [void] $shell.AddScript($setup).Invoke()
        $shell.Dispose()
        $script:Fakes[$Address] = $runspace
    }
}

AfterAll {
    & $module { param($path) $script:Inventory.Path = $path } $saved
    $env:PATH = $pathBefore
}

# Each kind of server on the system whose paths it uses
$kinds = @(
    @{ Kind = 'Windows'; Transport = 'WinRM'; Skip = -not $IsWindows }
    @{ Kind = 'Linux'; Transport = 'SSH'; Skip = [bool] $IsWindows }
)
foreach ($kind in $kinds) {
    Describe "Fake $($kind.Kind) servers" -Skip:$kind.Skip -ForEach @($kind) {

        BeforeEach {
            $script:Fakes = @{}
            $script:Opened = [System.Collections.Generic.List[string]]::new()
            $script:Closed = [System.Collections.Generic.List[string]]::new()
            # The network: a session to a fake server, or the error of a machine that does not answer
            # (a fake server has no port to knock at)
            Mock -ModuleName Lambek Get-LambekServerOff { @{} }
            Mock -ModuleName Lambek New-PSSession {
                $address = [string] @($ComputerName)[0]
                $script:Opened.Add("$address $ConfigurationName")
                if (-not $script:Fakes.ContainsKey($address)) { throw "Connecting to remote server $address failed: WinRM cannot complete the operation." }
                return [pscustomobject]@{ ComputerName = $address; Runspace = $script:Fakes[$address] }
            }
            Mock -ModuleName Lambek Remove-PSSession -RemoveParameterType Session { $script:Closed.Add($Session.ComputerName) }
            $audit = Join-Path $TestDrive "audit-$([guid]::NewGuid()).jsonl"
        }

        AfterEach {
            foreach ($runspace in $script:Fakes.Values) { $runspace.Dispose() }
            Get-ChildItem -LiteralPath $sshFolder -Directory | Remove-Item -Recurse -Force
        }

        It 'lists and copies on servers that work, through their JEA command alone, and closes every session it opens' {
            $shared = New-FakeLab -Transport $Transport -Behaviour 'Works', 'Works'
            $plan = New-LambekPlan "copy the .log files in $shared to $shared$($separator)copies on the lab servers"
            $approval = Approve-LambekPlan -Simulation (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit) -AuditPath $audit
            $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit

            $execution.Status | Should -Be 'Completed'
            @($execution.Servers.Status) | Should -Be @('Completed', 'Completed')
            Test-Path -LiteralPath (Join-Path $shared "copies$($separator)c.log") | Should -BeTrue
            if ($Transport -eq 'WinRM') {
                @($script:Opened | Select-Object -Unique) | Should -Be @('srv01.lab Lambek', 'srv02.lab Lambek')
                $script:Closed.Count | Should -Be $script:Opened.Count
            }
        }

        It 'puts back on the server what was deleted there, where it was' {
            $shared = New-FakeLab -Transport $Transport -Behaviour 'Works'
            $deleted = New-LambekPlan "delete the .log files in $shared on SRV01"
            $approval = Approve-LambekPlan -Simulation (Invoke-LambekPlan -Plan $deleted -Simulate -AuditPath $audit) -AuditPath $audit
            (Invoke-LambekPlan -Plan $deleted -Approval $approval -AuditPath $audit).Status | Should -Be 'Completed'
            Test-Path -LiteralPath (Join-Path $shared 'c.log') | Should -BeFalse

            $back = (Resolve-LambekFollowUp -Plan $deleted -Text 'restore them').Plan
            @($back.Targets.Name) | Should -Be @('SRV01')
            # (said without its hyphen, the pronoun is no article: "restaure les")
            foreach ($said in 'restaure-les', 'restaure les') { @((Resolve-LambekFollowUp -Plan $deleted -Text $said).Plan.Targets.Name) | Should -Be @('SRV01') }
            $simulation = Invoke-LambekPlan -Plan $back -Simulate -AuditPath $audit
            $simulation.Steps[0].Affected | Should -Be @("SRV01: $(Join-Path $shared 'c.log')")
            Test-Path -LiteralPath (Join-Path $shared 'c.log') | Should -BeFalse
            $approval = Approve-LambekPlan -Simulation $simulation -AuditPath $audit
            (Invoke-LambekPlan -Plan $back -Approval $approval -AuditPath $audit).Status | Should -Be 'Completed'
            Test-Path -LiteralPath (Join-Path $shared 'c.log') | Should -BeTrue
        }

        It 'shows the processes of a server, which are never twice the same' {
            New-FakeLab -Transport $Transport -Behaviour 'Works' | Out-Null
            foreach ($name in 'audit', 'system') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$name" | Out-Null }
            $execution = Invoke-LambekPlan -Plan (New-LambekPlan 'show the processes on SRV01') -AuditPath $audit

            $execution.Status | Should -Be 'Completed'
            @($execution.Steps[0].Output).Count | Should -BeGreaterThan 0
            @($execution.Steps[0].Output.Server | Select-Object -Unique) | Should -Be @('SRV01')
        }

        It 'says a server that is off does not answer, and still does the others' {
            $shared = New-FakeLab -Transport $Transport -Behaviour 'Works', 'Off', 'Works'
            $plan = New-LambekPlan "list the files in $shared on the lab servers"
            $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit

            $execution.Status | Should -Be 'Completed'
            ($execution.Servers | Where-Object Name -EQ 'SRV02').Status | Should -Be 'Unreachable'
            @($execution.Steps[0].Output.Server | Select-Object -Unique) | Should -Be @('SRV01', 'SRV03')
            ConvertTo-LambekAnswer -Plan $plan -Execution $execution | Should -BeLike '*SRV02: nothing was done there (it does not answer).*'
        }

        It 'asks about a word the one folder of a server does not explain, and deletes nothing: <Text>' -ForEach @(
            @{ Text = 'delete the files of the planet on SRV01' }
            @{ Text = 'supprime tous les fichiers de la planète sur SRV01' }
            @{ Text = 'delete the .log files on SRV01 if the backup is done' }
            @{ Text = 'delete the old files on SRV01' }
        ) {
            New-FakeLab -Transport $Transport -Behaviour 'Works' | Out-Null
            (New-LambekPlan $Text).Status | Should -Be 'NeedsInput'
            (New-LambekPlan 'delete all the files on SRV01').Status | Should -Be 'Ready'
        }

        It 'says in numbers what was done, and where' {
            $shared = New-FakeLab -Transport $Transport -Behaviour 'Works', 'Off'
            $plan = New-LambekPlan "list the files in $shared on the lab servers"
            $said = ConvertTo-LambekAnswer -Plan $plan -Execution (Invoke-LambekPlan -Plan $plan -AuditPath $audit) -Brief
            $said | Should -BeLike 'I found 1 file on SRV01*'
            $plan = New-LambekPlan "delete the .log files in $shared on SRV01"
            $approval = Approve-LambekPlan -Simulation (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit) -AuditPath $audit
            $said = ConvertTo-LambekAnswer -Plan $plan -Execution (Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit) -Brief
            $said | Should -BeLike '*I deleted 1 file on SRV01*'
        }

        It 'shows the disks of the servers that answer when another is off' {
            New-FakeLab -Transport $Transport -Behaviour 'Works', 'Off' | Out-Null
            foreach ($name in 'audit', 'system') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$name" | Out-Null }
            $plan = New-LambekPlan 'show the disk space on the lab servers'
            $execution = Invoke-LambekPlan -Plan $plan -AuditPath $audit
            $execution.Status | Should -Be 'Completed'
            @($execution.Steps[0].Output.Server | Select-Object -Unique) | Should -Be @('SRV01')
            ConvertTo-LambekAnswer -Plan $plan -Execution $execution -Brief | Should -Not -BeLike '*failed*'
        }

        It 'stops a server that is too slow at its time, and closes what it opened' {
            New-FakeLab -Transport $Transport -Behaviour 'Slow' | Out-Null
            $server = [pscustomobject]@{ Name = 'SRV01'; Address = 'srv01.lab'; Port = 5985; Transport = $Transport; User = 'lambek' }
            $clock = [System.Diagnostics.Stopwatch]::StartNew()
            $problem = & $module {
                param($server)
                $handle = Start-LambekServerRequest -Server $server -Request @{ Mode = 'Simulate'; Steps = @() } -Seconds 3
                try { while ($null -eq (Receive-LambekServerRequest -Handle $handle)) { Start-Sleep -Milliseconds 50 } }
                catch { $_.Exception.Message }
            } $server

            $problem | Should -Be 'SRV01 did not answer in time.'
            $clock.Elapsed.TotalSeconds | Should -BeLessThan 15
            if ($Transport -eq 'WinRM') { @($script:Closed) | Should -Be @('srv01.lab') }
        }

        It 'says the error a server gave, and never takes it as done' {
            $shared = New-FakeLab -Transport $Transport -Behaviour 'Works', 'Error'
            $simulation = Invoke-LambekPlan -Plan (New-LambekPlan "list the files in $shared on the lab servers") -Simulate -AuditPath $audit

            $failed = $simulation.Servers | Where-Object Name -EQ 'SRV02'
            $failed.Status | Should -Be 'Unreachable'
            $failed.Reason | Should -BeLike '*Access is denied.*'
            ($simulation.Servers | Where-Object Name -EQ 'SRV01').Status | Should -Be 'Ready'
        }

        It 'never takes as done a server that answers <Behaviour>' -ForEach @(
            @{ Behaviour = 'Silent'; Reason = '*no answer*' }
            @{ Behaviour = 'NotJson'; Reason = 'SRV02 answered, but not as the Lambek endpoint does: is the endpoint installed there?' }
        ) {
            $shared = New-FakeLab -Transport $Transport -Behaviour 'Works', $Behaviour
            $simulation = Invoke-LambekPlan -Plan (New-LambekPlan "list the files in $shared on the lab servers") -Simulate -AuditPath $audit

            $failed = $simulation.Servers | Where-Object Name -EQ 'SRV02'
            $failed.Status | Should -Be 'Unreachable'
            $failed.Reason | Should -BeLike $Reason
            if ($Transport -eq 'WinRM') { $script:Closed.Count | Should -Be $script:Opened.Count }
        }

        It 'writes a server that fails in the middle of a run in the audit log, with its reason, and the others still run' {
            $shared = New-FakeLab -Transport $Transport -Behaviour 'Works', 'FailsOnRun', 'Works', 'Works'
            $plan = New-LambekPlan "copy the .log files in $shared to $shared$($separator)copies on the lab servers"
            $approval = Approve-LambekPlan -Simulation (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit) -AuditPath $audit
            $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit

            $execution.Status | Should -Be 'Failed'
            ($execution.Servers | Where-Object Name -EQ 'SRV02').Status | Should -Be 'Failed'
            @($execution.Servers | Where-Object Status -EQ 'Completed').Name | Should -Be @('SRV01', 'SRV03', 'SRV04')
            $written = @(Get-LambekAudit -Path $audit -PlanHash $plan.PlanHash | Where-Object Event -EQ 'ServerFailed')
            $written.Server | Should -Be 'SRV02'
            $written.Detail | Should -BeLike '*not enough space on the disk*'
        }

        It 'runs nothing when the files changed on a server after the yes' {
            $shared = New-FakeLab -Transport $Transport -Behaviour 'Works', 'Works'
            $plan = New-LambekPlan "copy the .log files in $shared to $shared$($separator)copies on the lab servers"
            $approval = Approve-LambekPlan -Simulation (Invoke-LambekPlan -Plan $plan -Simulate -AuditPath $audit) -AuditPath $audit
            Set-Content -LiteralPath (Join-Path $shared 'd.log') -Value 'd'
            $execution = Invoke-LambekPlan -Plan $plan -Approval $approval -AuditPath $audit

            $execution.Status | Should -Be 'Refused'
            $execution.Reason | Should -BeLike 'The servers or their files changed*'
            Test-Path -LiteralPath (Join-Path $shared 'copies') | Should -BeFalse
        }
    }
}
