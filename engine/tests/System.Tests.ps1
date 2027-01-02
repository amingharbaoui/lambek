# The system pack: disks, services, processes and the system log, read and changed through the functions of
# dsl/system/LambekSystem.psm1 only. Linux programs (systemctl, journalctl) are played by fake ones on the PATH, so
# the same tests run anywhere; the rest is the real code.

BeforeAll {
    Import-Module "$PSScriptRoot/../Lambek/Lambek.psd1" -Force
    Import-Module "$PSScriptRoot/../../endpoint/LambekEndpoint/LambekEndpoint.psd1" -Force
    foreach ($pack in 'files', 'audit', 'system') { Import-LambekPack -Path "$PSScriptRoot/../../dsl/$pack" | Out-Null }

    $module = Get-Module Lambek
    $saved = & $module { $script:Inventory.Path }
    $pack = & $module { Get-LambekAction -Id 'system.services' }

    # A script of the pack, run in Lambek's sandbox as a step is: simulated (-WhatIf) unless told otherwise
    function Invoke-SystemScript {
        param([string] $Script, [switch] $Run)
        & $module {
            param($script, $pack, $simulate)
            Invoke-LambekSandbox -Script $script -Commands $pack.Pack.Commands -Modules $pack.Pack.Modules -Programs $pack.Pack.Programs -Simulate:$simulate
        } $Script $pack (-not $Run)
    }

    # Fake systemctl and journalctl: they answer what a system with systemd answers, and note what they were asked
    $fake = Join-Path $TestDrive 'fakebin'
    New-Item -ItemType Directory -Path $fake -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $fake 'systemctl.ps1') -Value @'
$folder = Split-Path -Parent $MyInvocation.MyCommand.Path
Add-Content -LiteralPath (Join-Path $folder 'asked.txt') -Value ($args -join ' ')
if ($args[0] -eq 'list-units') {
    'nginx.service      loaded active   running A high performance web server'
    'sshd.service       loaded active   running OpenBSD Secure Shell server'
    'cron.service       loaded inactive dead    Regular background program processing daemon'
    'broken.service     loaded failed   failed  A service that failed'
    'gone.service       not-found inactive dead gone.service'
    exit 0
}
exit 0
'@
    Set-Content -LiteralPath (Join-Path $fake 'journalctl.ps1') -Value @'
'{"__REALTIME_TIMESTAMP":"1765584000000000","PRIORITY":"3","SYSLOG_IDENTIFIER":"kernel","MESSAGE":"disk error on sda\nsecond line"}'
'{"__REALTIME_TIMESTAMP":"1765583000000000","PRIORITY":"4","SYSLOG_IDENTIFIER":"sshd","MESSAGE":"too many tries"}'
'@
    # (and df as on WSL: the root, a disk, the kernel headers mounted from an image, full, and C: seen without its size)
    Set-Content -LiteralPath (Join-Path $fake 'df.ps1') -Value @'
'Filesystem 1-blocks Used Available Capacity Mounted on'
'/dev/sdc 1081101176832 5046587392 1021077889024 1% /'
'/dev/sde 101498880 101498880 0 100% /usr/src/linux-headers-6.18.58.1-microsoft-standard-WSL2'
'/dev/loop0 57671680 57671680 0 100% /snap/core/1'
'/dev/sdf 1048576000 524288000 524288000 50% /media/old disk'
'C:\ 0 0 0 0% /mnt/c'
'tmpfs 8243208192 0 8243208192 0% /run/user/1000'
'/dev/sdd 536870912000 107374182400 429496729600 20% /data'
'@
    # (what /proc/mounts says on WSL: the kernel headers mounted read-only, from a disk, not from /dev/loop)
    Set-Content -LiteralPath (Join-Path $fake 'mounts') -Value @(
        '/dev/sdc / ext4 rw,relatime 0 0'
        '/dev/sde /usr/src/linux-headers-6.18.58.1-microsoft-standard-WSL2 ext4 ro,relatime 0 0'
        '/dev/sdd /data ext4 rw,relatime 0 0'
        '/dev/sdf /media/old\040disk ext4 ro,relatime 0 0'
    )
    foreach ($name in 'systemctl', 'journalctl', 'df') {
        if ($IsWindows) { Set-Content -LiteralPath (Join-Path $fake "$name.cmd") -Value "@pwsh -NoProfile -File `"%~dp0$name.ps1`" %*" }
        else {
            Set-Content -LiteralPath (Join-Path $fake $name) -Value "#!/bin/sh`nexec pwsh -NoProfile -File `"`$(dirname `"`$0`")/$name.ps1`" `"`$@`""
            & chmod +x (Join-Path $fake $name)
        }
    }
}

AfterAll {
    & $module { param($path) $script:Inventory.Path = $path } $saved
}

Describe 'Reading what is asked of the system' {

    It 'reads "<Text>" as <Action>' -ForEach @(
        @{ Text = "affiche l'espace disque"; Action = 'system.disk'; Values = @{} }
        @{ Text = 'show the disk space'; Action = 'system.disk'; Values = @{} }
        @{ Text = 'affiche les services arrêtés'; Action = 'system.services'; Values = @{ Status = 'Stopped' } }
        @{ Text = 'show the running services'; Action = 'system.services'; Values = @{ Status = 'Running' } }
        @{ Text = 'affiche les services actifs'; Action = 'system.services'; Values = @{ Status = 'Running' } }
        @{ Text = 'quels services sont arrêtés'; Action = 'system.services'; Values = @{ Status = 'Stopped' } }
        @{ Text = 'affiche le journal système'; Action = 'system.log'; Values = @{} }
        @{ Text = 'show the system log'; Action = 'system.log'; Values = @{} }
        @{ Text = 'affiche le service ssh'; Action = 'system.services'; Values = @{ Name = 'ssh' } }
        @{ Text = 'redémarre le service nginx'; Action = 'system.service-restart'; Values = @{ Name = 'nginx' } }
        @{ Text = 'restart nginx'; Action = 'system.service-restart'; Values = @{ Name = 'nginx' } }
        @{ Text = 'restart the sshd service'; Action = 'system.service-restart'; Values = @{ Name = 'sshd' } }
        @{ Text = 'arrête le service cron'; Action = 'system.service-stop'; Values = @{ Name = 'cron' } }
        @{ Text = 'démarre le service procps'; Action = 'system.service-start'; Values = @{ Name = 'procps' } }
        @{ Text = 'affiche les 5 processus qui prennent le plus de mémoire'; Action = 'system.processes'; Values = @{ Count = 5; Order = 'memory' } }
        @{ Text = 'show the 3 processes using the most cpu'; Action = 'system.processes'; Values = @{ Count = 3; Order = 'cpu' } }
        @{ Text = 'tue le processus notepad'; Action = 'system.process-stop'; Values = @{ Process = 'notepad' } }
        @{ Text = 'kill the process 4242'; Action = 'system.process-stop'; Values = @{ Process = 4242 } }
        @{ Text = 'affiche les erreurs du journal système'; Action = 'system.log'; Values = @{ Level = 'Error' } }
        @{ Text = 'affiche les 20 dernières erreurs du journal système'; Action = 'system.log'; Values = @{ Level = 'Error'; Count = 20 } }
        @{ Text = 'show the warnings of the system log'; Action = 'system.log'; Values = @{ Level = 'Warning' } }
        # (the model of English reads "show" before "the last" as "showed", a typo it guesses: a guess never makes it a story)
        @{ Text = 'show the last errors of the system log'; Action = 'system.log'; Values = @{ Level = 'Error' } }
        @{ Text = 'show the last 20 errors of the system log'; Action = 'system.log'; Values = @{ Level = 'Error'; Count = 20 } }
        @{ Text = 'show the free disk space'; Action = 'system.disk'; Values = @{} }
        @{ Text = 'show the services named nginx'; Action = 'system.services'; Values = @{ Name = 'nginx' } }
        @{ Text = 'affiche les services nommés nginx'; Action = 'system.services'; Values = @{ Name = 'nginx' } }
        @{ Text = 'show the processes named chrome'; Action = 'system.processes'; Values = @{ Name = 'chrome' } }
        # (the word after the name says it is a process, not a service)
        @{ Text = 'stop the notepad process'; Action = 'system.process-stop'; Values = @{ Process = 'notepad' } }
    ) {
        $plan = New-LambekPlan -Text $Text
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be $Action
        foreach ($name in $Values.Keys) { @($plan.Steps[0].Parameters[$name])[0] | Should -Be $Values[$name] }
    }

    It 'takes what is named as the place a preposition waits for, to read: "<Text>"' -ForEach @(
        @{ Text = 'show the free space on the disks'; Action = 'system.disk' }
        @{ Text = 'show the errors in the system log'; Action = 'system.log' }
        @{ Text = 'afficher les erreurs dans le journal du systeme'; Action = 'system.log' }
        @{ Text = 'afficher l espace libre sur les disques'; Action = 'system.disk' }
    ) {
        $plan = New-LambekPlan $Text
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be $Action
    }

    It 'never changes anything on that wider reading: "<Text>"' -ForEach @(
        @{ Text = 'restart the nginx service on the disk' }
        @{ Text = 'stop the notepad process on the disk' }
        @{ Text = 'delete the .log files on the disk' }
        @{ Text = 'create a folder named reports in /tmp/lambek on the disk' }
    ) {
        (New-LambekPlan $Text).Status | Should -Be 'NeedsInput'
    }

    It 'says the plan back in words that read the same: "<Text>"' -ForEach @(
        @{ Text = 'affiche les services arrêtés'; Said = 'afficher les services arrêtés' }
        @{ Text = 'affiche les 5 processus qui prennent le plus de mémoire'; Said = 'afficher les 5 processus par mémoire' }
        @{ Text = 'redémarre le service nginx'; Said = 'redémarrer le service nginx' }
        @{ Text = 'affiche les erreurs du journal système'; Said = 'afficher les erreurs du journal du système' }
        @{ Text = 'show the stopped services'; Said = 'show the stopped services' }
        @{ Text = 'show the disk space'; Said = 'show the disk space' }
        @{ Text = 'show the nginx service'; Said = 'show the nginx service' }
        @{ Text = 'show the last 20 errors of the system log'; Said = 'show the last 20 errors of the system log' }
    ) {
        $hosted = & $module { param($p) ConvertTo-LambekHostPlan -Id 'p' -Plan $p } (New-LambekPlan -Text $Text)
        $hosted.sentences[0] | Should -BeExactly $Said
    }

    It 'understands every example of the pack, and says each plan back without a value left over, in <Language>' -ForEach @(
        @{ Language = 'en' }
        @{ Language = 'fr' }
    ) {
        $data = Get-Content -LiteralPath "$PSScriptRoot/../../dsl/system/pack.json" -Raw | ConvertFrom-Json -AsHashtable
        $examples = @(foreach ($action in $data.Actions) { @($action.Examples[$Language]) })
        foreach ($example in $examples) {
            $plan = New-LambekPlan -Text $example -NoRecall
            $plan.Steps[0].Action | Should -Not -BeNullOrEmpty -Because $example
            $hosted = & $module { param($p) ConvertTo-LambekHostPlan -Id 'p' -Plan $p } $plan
            $hosted.sentences[0] | Should -Not -Match '\(' -Because $example
        }
    }

    It 'says why a server did not answer, or refused, in words and in the language of the request' {
        & $module { ConvertTo-LambekReason -Text 'LNX01: banner exchange: Connection to UNKNOWN port -1: Connection refused' -Language fr } |
            Should -BeExactly "La machine est éteinte, ou SSH n'y tourne pas."
        & $module { ConvertTo-LambekReason -Text 'Step 1 is refused on this server: it uses Get-LambekDisk, which is not allowed here.' -Language en } |
            Should -BeExactly "Lambek's endpoint on this server is older than Lambek and does not know Get-LambekDisk: install it again on the server."
        # (a command that is no function of Lambek is refused as it was said: the endpoint is right to refuse it)
        & $module { ConvertTo-LambekReason -Text 'Step 1 is refused on this server: it uses Remove-Item, which is not allowed here.' -Language en } |
            Should -BeLike '*Remove-Item, which is not allowed here.'
    }

    It 'says what a yes would do with the name of the service, and why a step cannot be done, in the language of the answer' {
        $plan = New-LambekPlan -Text 'redémarre le service nothere'
        $simulation = Invoke-LambekPlan -Plan $plan -Simulate
        ConvertTo-LambekAnswer -Plan $plan -Simulation $simulation -Brief | Should -BeExactly "L'étape 1 a échoué : Il n'y a pas de service nommé nothere sur ce système."
        $own = (Get-Process -Id $PID).ProcessName
        $plan = New-LambekPlan -Text "arrête le processus $own"
        ConvertTo-LambekAnswer -Plan $plan -Simulation (Invoke-LambekPlan -Plan $plan -Simulate) -Brief | Should -BeLike "L'étape 1 a échoué : Lambek n'arrête pas $own (*) : le système ou Lambek lui-même en a besoin."
    }

    It 'never changes a name it reads as a service into a word of the language ("procps" is no "procès")' {
        (New-LambekPlan -Text 'redémarre le service procps').Steps[0].Parameters['Name'] | Should -BeExactly 'procps'
    }

    It 'asks, and never acts, when "maybe" is said' {
        $plan = New-LambekPlan -Text 'redémarre peut-être nginx'
        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Doubt.Word | Should -Be 'peut-être'
    }

    It 'still reads the files and the audit log as before' {
        (New-LambekPlan -Text 'liste les fichiers dans C:\Temp').Steps[0].Action | Should -Be 'files.list'
        (New-LambekPlan -Text "affiche le journal d'audit").Steps[0].Action | Should -Be 'audit.show'
    }

    It 'offers the system log among the logs when the log is not said' {
        $plan = New-LambekPlan -Text 'affiche le journal'
        $hosted = & $module { param($p) ConvertTo-LambekHostPlan -Id 'p' -Plan $p } $plan
        $offer = @($hosted.steps[0].offers | Where-Object label -EQ 'Le journal du système')[0]
        $offer.say | Should -Be 'affiche les erreurs du journal système'
        $offer.send | Should -BeTrue
    }
}

Describe 'The functions of the system, in the sandbox' {

    It 'gives the disks with their size, what is used and what is free' {
        $run = Invoke-SystemScript -Script '$items = Get-LambekDisk'
        $run.Succeeded | Should -BeTrue
        $run.Items.Count | Should -BeGreaterThan 0
        # (a disk may keep room for the system: what is used and what is free never add up to more than its size)
        $run.Items[0].Size | Should -BeGreaterOrEqual ($run.Items[0].Used + $run.Items[0].Free)
    } -Skip:(-not $IsWindows -and -not (Get-Command df -ErrorAction SilentlyContinue))

    It 'gives each disk once, and no folder as a disk ("Temp:" is C:\Windows\Temp, on the disk C:\)' {
        $names = @((Invoke-SystemScript -Script '$items = Get-LambekDisk').Items | ForEach-Object Name)
        $names.Count | Should -Be @($names | Select-Object -Unique).Count
        foreach ($name in $names) { $name | Should -Match '^[A-Za-z]:\\$' }
    } -Skip:(-not $IsWindows)

    It 'gives the processes with their memory, the largest first' {
        $run = Invoke-SystemScript -Script '$items = Get-LambekProcess | Sort-Object Memory -Descending | Select-Object -First 3'
        $run.Succeeded | Should -BeTrue
        $run.Items.Count | Should -Be 3
        $run.Items[0].Memory | Should -BeGreaterOrEqual $run.Items[1].Memory
    }

    It 'never lets a script run a system program itself' {
        $run = Invoke-SystemScript -Script '& df -h'
        $run.Succeeded | Should -BeFalse
        $run.Error | Should -BeLike '*not recognized*'
    }

    It 'refuses a name that is no name of a service, and a service that is not there' {
        (Invoke-SystemScript -Script '$items = Restart-LambekService -Name ''x;rm''').Error | Should -Be "'x;rm' is not the name of a service."
        (Invoke-SystemScript -Script '$items = Restart-LambekService -Name ''nothere''').Error | Should -Be 'There is no service named nothere on this system.'
    }

    It 'never stops a process of the system, nor the one Lambek runs in' {
        $own = (Get-Process -Id $PID).ProcessName
        (Invoke-SystemScript -Script "`$items = Stop-LambekProcess -Target '$own'" -Run).Error | Should -BeLike "Lambek does not stop $own*"
        Get-Process -Id $PID | Should -Not -BeNullOrEmpty
    }

    It 'only says which process it would stop when simulated, then stops it when run' {
        # (a process of no importance: ping on Windows, sleep elsewhere; pwsh itself is one Lambek never stops)
        $sleeper = $(if ($IsWindows) { Start-Process -FilePath 'ping' -ArgumentList '-n', '60', '127.0.0.1' -WindowStyle Hidden -PassThru } else { Start-Process -FilePath 'sleep' -ArgumentList '60' -PassThru })
        try {
            $simulated = Invoke-SystemScript -Script "`$items = Stop-LambekProcess -Target '$($sleeper.Id)'"
            $simulated.Succeeded | Should -BeTrue
            $simulated.Items[0].Id | Should -Be $sleeper.Id
            $sleeper.HasExited | Should -BeFalse

            (Invoke-SystemScript -Script "`$items = Stop-LambekProcess -Target '$($sleeper.Id)'" -Run).Succeeded | Should -BeTrue
            $sleeper.WaitForExit(5000) | Should -BeTrue
        }
        finally { Stop-Process -Id $sleeper.Id -Force -ErrorAction SilentlyContinue }
    }
}

Describe 'Linux with systemd, played by fake programs' -Skip:$IsWindows {

    BeforeAll {
        $pathBefore = $env:PATH
        $env:PATH = $fake + [IO.Path]::PathSeparator + $env:PATH
        $env:LAMBEK_SYSTEMD = '1'
        $env:LAMBEK_MOUNTS = Join-Path $fake 'mounts'
    }

    AfterAll {
        $env:PATH = $pathBefore
        $env:LAMBEK_SYSTEMD = $null
        $env:LAMBEK_MOUNTS = $null
    }

    BeforeEach { Remove-Item -LiteralPath (Join-Path $fake 'asked.txt') -ErrorAction SilentlyContinue }

    It 'reads the services and their state from systemctl, without the units that are not there' {
        $run = Invoke-SystemScript -Script '$items = Get-LambekService'
        $run.Succeeded | Should -BeTrue
        @($run.Items.Name) | Should -Be @('broken', 'cron', 'nginx', 'sshd')
        @($run.Items.Status) | Should -Be @('Failed', 'Stopped', 'Running', 'Running')
    }

    It 'restarts a service with systemctl only when it runs, never when simulated' {
        (Invoke-SystemScript -Script '$items = Restart-LambekService -Name nginx').Succeeded | Should -BeTrue
        Get-Content -LiteralPath (Join-Path $fake 'asked.txt') | Should -Not -Contain 'restart nginx.service'

        (Invoke-SystemScript -Script '$items = Restart-LambekService -Name nginx' -Run).Succeeded | Should -BeTrue
        Get-Content -LiteralPath (Join-Path $fake 'asked.txt') | Should -Contain 'restart nginx.service'
    }

    It 'never stops the service of the session it works through' {
        (Invoke-SystemScript -Script '$items = Stop-LambekService -Name sshd').Error | Should -Be 'Lambek does not stop sshd: the system, or the session Lambek works through, needs it.'
    }

    It 'gives the disks of WSL without what is mounted read-only, nor the drive of Windows without its size' {
        $run = Invoke-SystemScript -Script '$items = Get-LambekDisk'
        $run.Succeeded | Should -BeTrue
        @($run.Items.Name) | Should -Be @('/', '/data')
        $run.Items[1].UsedPercent | Should -Be 20
    }

    It 'reads the last errors of the journal, the first line of each message' {
        $run = Invoke-SystemScript -Script '$items = Get-LambekSystemLog -Level Warning -Count 2'
        $run.Succeeded | Should -BeTrue
        @($run.Items.Level) | Should -Be @('Error', 'Warning')
        $run.Items[0].Source | Should -Be 'kernel'
        $run.Items[0].Message | Should -Be 'disk error on sda'
    }
}

Describe 'On servers' {

    BeforeAll {
        $lab = Join-Path $TestDrive 'lab'
        $root = Join-Path $lab 'files'
        New-Item -ItemType Directory -Path $root, (Join-Path $lab 'trash') -Force | Out-Null
        $config = Join-Path $lab 'endpoint.psd1'
        Set-Content -LiteralPath $config -Value "@{ Roots = '$root'; Trash = '$(Join-Path $lab 'trash')' }"
        $transport = if ($IsWindows) { 'WinRM' } else { 'SSH' }
        $inventory = Join-Path $lab 'servers.psd1'
        Set-Content -LiteralPath $inventory -Value "@{`nSRV01 = @{ Address = 'srv01.lab'; Transport = '$transport'; Groups = 'lab'; Roots = '$root' }`nSRV02 = @{ Address = 'srv02.lab'; Transport = '$transport'; Groups = 'lab'; Roots = '$root' }`n}"
        & $module { param($path) $script:Inventory.Path = $path } $inventory
        # (no port of theirs to knock at: they are played here)
        Mock -ModuleName Lambek Get-LambekServerOff { @{} }
        Mock -ModuleName Lambek Start-LambekServerRequest {
            $env:LAMBEK_ENDPOINT_CONFIG = $config
            try { return [pscustomobject]@{ Server = $Server; Answer = (Invoke-LambekEndpoint -Request ($Request | ConvertTo-Json -Depth 8) | ConvertFrom-Json -AsHashtable) } }
            finally { $env:LAMBEK_ENDPOINT_CONFIG = $null }
        }
    }

    It 'gives the rows of each server, after its name, as this machine gives them' {
        $plan = New-LambekPlan -Text 'show the 3 processes using the most memory on the lab servers'
        $execution = Invoke-LambekPlan -Plan $plan

        $execution.Status | Should -Be 'Completed'
        $rows = @($execution.Steps[0].Output)
        $rows.Count | Should -Be 6
        @($rows.Server | Select-Object -Unique) | Should -Be @('SRV01', 'SRV02')
        $rows[0].PSObject.Properties.Name | Should -Be @('Server', 'Name', 'Id', 'CPU', 'Memory')
    }

    It 'refuses on the server a script that calls a system program' {
        $answer = Invoke-LambekEndpoint -Request (@{ Mode = 'Simulate'; Steps = @(@{ Step = 1; Script = '& systemctl restart nginx' }) } | ConvertTo-Json -Depth 5) -ConfigPath $config | ConvertFrom-Json
        $answer.Status | Should -Be 'Refused'
        $answer.Reason | Should -BeLike '*not named*'
    }
}

Describe 'The name of a service, among slips' {

    It 'never changes the name: "<Text>" is about the service <Name>' -ForEach @(
        @{ Text = 'stopp the servce spooler'; Name = 'spooler' }
        @{ Text = 'arrette le servise spoler'; Name = 'spoler' }
    ) {
        $plan = New-LambekPlan -Text $Text
        $plan.Steps[0].Action | Should -Be 'system.service-stop'
        $plan.Steps[0].Parameters.Name | Should -Be $Name
    }
}

Describe 'The services and the processes, in the languages the pack was not written in' {

    It '"<Text>" is <Action> on <Name>, said "<Said>"' -ForEach @(
        @{ Text = 'Detiene el servicio spooler'; Action = 'system.service-stop'; Name = 'spooler'; Said = 'detener el servicio spooler' }
        @{ Text = 'Inicia el servicio spooler'; Action = 'system.service-start'; Name = 'spooler'; Said = 'iniciar el servicio spooler' }
        @{ Text = 'Ferma il servizio spooler'; Action = 'system.service-stop'; Name = 'spooler'; Said = 'fermare il servizio spooler' }
        @{ Text = 'Avvia il servizio spooler'; Action = 'system.service-start'; Name = 'spooler'; Said = 'avviare il servizio spooler' }
        @{ Text = 'Pare o serviço spooler'; Action = 'system.service-stop'; Name = 'spooler'; Said = 'parar o serviço spooler' }
        @{ Text = 'Start de service spooler'; Chat = 'nl'; Action = 'system.service-start'; Name = 'spooler'; Said = 'de service spooler starten' }
        @{ Text = 'Stop het proces notepad'; Action = 'system.process-stop'; Name = 'notepad'; Said = 'het proces notepad stoppen' }
        @{ Text = 'Starte den Dienst spooler'; Action = 'system.service-start'; Name = 'spooler'; Said = 'spooler starten' }
        @{ Text = 'den Dienst spooler starten'; Action = 'system.service-start'; Name = 'spooler'; Said = 'spooler starten' }
        @{ Text = 'restart service spooler'; Action = 'system.service-restart'; Name = 'spooler'; Said = 'restart the service spooler' }
        @{ Text = 'stop service spooler'; Action = 'system.service-stop'; Name = 'spooler'; Said = 'stop the service spooler' }
    ) {
        # (the language of the chat, as the app says it: "start de service" may be Dutch or French)
        $hint = if ($Chat) { $Chat } else { $null }
        & $module { param($hint) $script:LanguageHint = $hint } $hint
        try { $plan = New-LambekPlan -Text $Text }
        finally { & $module { $script:LanguageHint = $null } }
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be $Action
        @($plan.Steps[0].Parameters.Values) | Should -Be @($Name)
        ConvertTo-LambekAnswer -Plan $plan | Should -BeLike "*$Said*"
    }

    It 'asks which one in the language: "<Text>"' -ForEach @(
        @{ Text = 'Detiene un servicio'; Action = 'system.service-stop'; Question = '¿Qué servicio?' }
        @{ Text = 'Inicia un servicio deshabilitado'; Action = 'system.service-start'; Question = '¿Qué servicio?' }
        @{ Text = 'Stop een service'; Action = 'system.service-stop'; Question = 'Welke service?' }
        @{ Text = 'Ferma un servizio'; Action = 'system.service-stop'; Question = 'Che servizio?' }
    ) {
        $plan = New-LambekPlan -Text $Text
        $plan.Status | Should -Be 'NeedsInput'
        $plan.Steps[0].Action | Should -Be $Action
        $plan.Steps[0].Parameters.Count | Should -Be 0
        @($plan.Steps[0].Questions) | Should -Be @($Question)
    }

    It 'takes no word of the sentence as a name: "<Text>"' -ForEach @(
        @{ Text = 'Start de service opnieuw'; Chat = 'nl' }
        @{ Text = 'die Dienste zeigen' }
        @{ Text = 'Welke services draaien er?' }
        @{ Text = 'El servicio activo' }
    ) {
        $hint = if ($Chat) { $Chat } else { $null }
        & $module { param($hint) $script:LanguageHint = $hint } $hint
        try { $plan = New-LambekPlan -Text $Text }
        finally { & $module { $script:LanguageHint = $null } }
        @($plan.Steps | Where-Object { $_.Action -and $_.Parameters -and ($_.Parameters.Contains('Name') -or $_.Parameters.Contains('Process')) }).Count | Should -Be 0
    }

    It 'does not ask which service for "<Text>"' -ForEach @(
        @{ Text = 'Show the running processes' }
        @{ Text = 'list running processes' }
    ) {
        $plan = New-LambekPlan -Text $Text
        $plan.Status | Should -Be 'Ready'
        $plan.Steps[0].Action | Should -Be 'system.processes'
    }

    It 'does not take what an order is for as the order: "<Text>"' -ForEach @(
        @{ Text = 'Cambia el aviso para mostrar la fecha actual primero' }
    ) {
        $plan = New-LambekPlan -Text $Text
        $plan.Status | Should -Not -Be 'Ready'
        $plan.Steps[0].Action | Should -BeNullOrEmpty
    }

    It 'never stops a service for what is no service: "<Text>"' -ForEach @(
        @{ Text = 'stop the music' }
        @{ Text = 'start the car' }
        @{ Text = 'no detengas el servicio spooler' }
        @{ Text = 'stop de service spooler niet' }
    ) {
        (New-LambekPlan -Text $Text).Status | Should -Not -Be 'Ready'
    }
}
