#Requires -Version 7.2
# What Lambek may read and do on a system: its disks, its services, its processes and its system log, on Windows and
# on Linux. The scripts of a plan never call a system program themselves: they call these functions, which check
# what they are given (a service must exist, its name has only the letters a name has, a process of the system itself
# is never stopped) and honour -WhatIf, so a plan is simulated first. The programs they use (systemctl, journalctl,
# service, df) are hidden from the scripts and only these functions can run them, as in a JEA session.
# On Linux, systemd is used when the system runs it; without it (WSL, containers) the service command and the files
# of /var/log are. Every function gives rows with the same names on both systems.

Set-StrictMode -Version Latest

# The services Lambek never stops: what carries the session it works through (WinRM, SSH) and what the system cannot
# do without; and those it never restarts either, as that would cut the session in the middle of its answer
$script:KeepRunning = @('WinRM', 'ssh', 'sshd', 'RpcSs', 'RpcEptMapper', 'DcomLaunch', 'EventLog', 'LSM', 'systemd-journald', 'systemd-logind', 'dbus')
$script:NeverRestart = @('WinRM', 'RpcSs', 'RpcEptMapper', 'DcomLaunch')

# The processes Lambek never stops: the system itself, and what keeps the machine reachable
$script:Vital = @('System', 'Idle', 'smss', 'csrss', 'wininit', 'winlogon', 'services', 'lsass', 'svchost', 'init', 'systemd', 'sshd', 'pwsh', 'powershell', 'wsmprovhost')

function Test-LambekSystemd {
    # True when this Linux runs systemd (WSL without it, and most containers, do not)
    [CmdletBinding()]
    [OutputType([bool])]
    param()
    # (LAMBEK_SYSTEMD, 1 or 0, says it instead: for the tests, which play systemctl and journalctl)
    if ($env:LAMBEK_SYSTEMD -in '0', '1') { return (-not $IsWindows) -and $env:LAMBEK_SYSTEMD -eq '1' }
    return (-not $IsWindows) -and (Test-Path -LiteralPath '/run/systemd/system')
}

function Invoke-LambekProgram {
    # Runs one system program and gives its lines; a failure says what the program said
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [string[]] $Arguments = @()
    )

    $lines = @(& $Name @Arguments 2>&1 | ForEach-Object { [string] $_ })
    if ($LASTEXITCODE -ne 0) {
        $said = ($lines | Where-Object { $_.Trim() }) -join ' '
        throw "$Name $($Arguments -join ' ') failed: $said"
    }
    return $lines
}

function Get-LambekDisk {
    <#
    .SYNOPSIS
        The disks of this system: their size, what is used and what is free, in bytes.
    .EXAMPLE
        Get-LambekDisk | Where-Object Free -LT 10GB
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    if ($IsWindows) {
        # (a drive of a disk only, "C:\": PowerShell also makes drives of folders, "Temp:" for C:\Windows\Temp, which
        # are no disks and would say the same disk twice)
        foreach ($drive in @(Get-PSDrive -PSProvider FileSystem | Where-Object { $null -ne $_.Used -and $_.Root -match '^[A-Za-z]:\\$' })) {
            $size = [long] $drive.Used + [long] $drive.Free
            [pscustomobject]@{ Name = $drive.Root; Size = $size; Used = [long] $drive.Used; Free = [long] $drive.Free; UsedPercent = $(if ($size -gt 0) { [int] [math]::Round(100 * $drive.Used / $size) } else { 0 }) }
        }
        return
    }
    # (the places mounted read-only, from /proc/mounts: an image such as a snap or the kernel headers of WSL, full by
    # design, is no space anyone can fill or free; LAMBEK_MOUNTS names another file, for the tests)
    $readOnly = @{}
    $mounts = $(if ($env:LAMBEK_MOUNTS) { $env:LAMBEK_MOUNTS } else { '/proc/mounts' })
    if ([IO.File]::Exists($mounts)) {
        foreach ($entry in [IO.File]::ReadAllLines($mounts)) {
            $fields = $entry -split ' '
            if ($fields.Count -lt 4 -or ",$($fields[3])," -notmatch ',ro,') { continue }
            # (a space in a mount point is written \040 there)
            $readOnly[[regex]::Replace($fields[1], '\\([0-7]{3})', { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 8) })] = $true
        }
    }

    # (df -P: one line each, sizes in bytes; the disks of the machine, its root, and the Windows drives of WSL. Not a
    # place mounted read-only, other than the root; nor a disk that gives no size, as a drive of Windows seen from WSL)
    foreach ($line in @(Invoke-LambekProgram -Name 'df' -Arguments @('-P', '-B1') | Select-Object -Skip 1)) {
        if ($line -notmatch '^(?<source>.+?)\s+(?<size>\d+)\s+(?<used>\d+)\s+(?<free>\d+)\s+(?<percent>\d+)%\s+(?<mount>.+)$') { continue }
        $source = $Matches['source']
        $mount = $Matches['mount']
        if ($mount -ne '/' -and $source -notlike '/dev/*' -and $source -notmatch '^[A-Za-z]:\\') { continue }
        if ($source -like '/dev/loop*' -or [long] $Matches['size'] -eq 0) { continue }
        if ($mount -ne '/' -and $readOnly.ContainsKey($mount)) { continue }
        [pscustomobject]@{ Name = $mount; Size = [long] $Matches['size']; Used = [long] $Matches['used']; Free = [long] $Matches['free']; UsedPercent = [int] $Matches['percent'] }
    }
}

function Get-LambekService {
    <#
    .SYNOPSIS
        The services of this system, with their state: Running, Stopped, Failed, Starting or Stopping.
    .PARAMETER Name
        Only the services with these names (a name may end with *).
    .EXAMPLE
        Get-LambekService | Where-Object Status -EQ 'Stopped'
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string[]] $Name)

    $rows = @(
        if ($IsWindows) {
            foreach ($service in @(Get-Service -ErrorAction SilentlyContinue)) {
                [pscustomobject]@{ Name = $service.Name; Description = $service.DisplayName; Status = [string] $service.Status }
            }
        }
        elseif (Test-LambekSystemd) {
            $states = @{ active = 'Running'; inactive = 'Stopped'; failed = 'Failed'; activating = 'Starting'; deactivating = 'Stopping'; reloading = 'Running' }
            foreach ($line in @(Invoke-LambekProgram -Name 'systemctl' -Arguments @('list-units', '--type=service', '--all', '--no-legend', '--plain', '--no-pager'))) {
                if ($line -notmatch '^\s*(?<unit>\S+)\.service\s+(?<load>\S+)\s+(?<active>\S+)\s+\S+\s*(?<text>.*)$' -or $Matches['load'] -eq 'not-found') { continue }
                $state = $(if ($states.ContainsKey($Matches['active'])) { $states[$Matches['active']] } else { $Matches['active'] })
                [pscustomobject]@{ Name = $Matches['unit']; Description = $Matches['text'].Trim(); Status = $state }
            }
        }
        else {
            # (without systemd: "service --status-all" says [ + ] for a running service, [ - ] for a stopped one)
            foreach ($line in @(Invoke-LambekProgram -Name 'service' -Arguments @('--status-all'))) {
                if ($line -notmatch '^\s*\[\s*(?<mark>[+?-])\s*\]\s+(?<name>\S+)') { continue }
                $state = switch ($Matches['mark']) { '+' { 'Running' } '-' { 'Stopped' } default { 'Unknown' } }
                [pscustomobject]@{ Name = $Matches['name']; Description = ''; Status = $state }
            }
        }
    )
    if ($Name) { $rows = @($rows | Where-Object { $row = $_; @($Name | Where-Object { $row.Name -like $_ }).Count -gt 0 }) }
    return ($rows | Sort-Object -Property Name)
}

function Get-LambekServiceToChange {
    # The one service a change is for: its name must be a name, and the service must be there
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string] $Name)

    if ($Name -notmatch '^[A-Za-z0-9][A-Za-z0-9_.@-]{0,127}$') { throw "'$Name' is not the name of a service." }
    $found = @(Get-LambekService | Where-Object Name -EQ $Name)
    if ($found.Count -eq 0) { throw "There is no service named $Name on this system." }
    return $found[0]
}

function Set-LambekServiceState {
    # Starts, stops or restarts one service, with what this system uses for it; -WhatIf only says it
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string] $Name,

        [Parameter(Mandatory)]
        [ValidateSet('Start', 'Stop', 'Restart')]
        [string] $Change
    )

    $service = Get-LambekServiceToChange -Name $Name
    if (($Change -eq 'Stop' -and $service.Name -in $script:KeepRunning) -or ($Change -eq 'Restart' -and $service.Name -in $script:NeverRestart)) {
        throw "Lambek does not $($Change.ToLowerInvariant()) $($service.Name): the system, or the session Lambek works through, needs it."
    }
    if (-not $PSCmdlet.ShouldProcess($service.Name, "$Change the service")) { return $service }
    if ($IsWindows) {
        switch ($Change) {
            'Start' { Start-Service -Name $service.Name -ErrorAction Stop -WhatIf:$false }
            'Stop' { Stop-Service -Name $service.Name -ErrorAction Stop -WhatIf:$false }
            'Restart' { Restart-Service -Name $service.Name -ErrorAction Stop -WhatIf:$false }
        }
    }
    elseif (Test-LambekSystemd) { Invoke-LambekProgram -Name 'systemctl' -Arguments @($Change.ToLowerInvariant(), "$($service.Name).service") | Out-Null }
    else { Invoke-LambekProgram -Name 'service' -Arguments @($service.Name, $Change.ToLowerInvariant()) | Out-Null }
    return (Get-LambekServiceToChange -Name $service.Name)
}

function Start-LambekService {
    <#
    .SYNOPSIS
        Starts one service. -WhatIf says it without doing it.
    .EXAMPLE
        Start-LambekService -Name nginx -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [string] $Name)
    Set-LambekServiceState -Name $Name -Change Start
}

function Stop-LambekService {
    <#
    .SYNOPSIS
        Stops one service. -WhatIf says it without doing it.
    .EXAMPLE
        Stop-LambekService -Name nginx -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [string] $Name)
    Set-LambekServiceState -Name $Name -Change Stop
}

function Restart-LambekService {
    <#
    .SYNOPSIS
        Restarts one service. -WhatIf says it without doing it.
    .EXAMPLE
        Restart-LambekService -Name nginx -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)] [string] $Name)
    Set-LambekServiceState -Name $Name -Change Restart
}

function Get-LambekProcess {
    <#
    .SYNOPSIS
        The processes of this system: name, id, processor time in seconds, memory in bytes.
    .PARAMETER Name
        Only the processes with these names (a name may end with *).
    .EXAMPLE
        Get-LambekProcess | Sort-Object Memory -Descending | Select-Object -First 10
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string[]] $Name)

    foreach ($process in @(Get-Process -ErrorAction SilentlyContinue)) {
        if ($Name -and @($Name | Where-Object { $process.ProcessName -like $_ }).Count -eq 0) { continue }
        $cpu = 0.0
        if ($null -ne $process.CPU) { $cpu = [math]::Round([double] $process.CPU, 1) }
        [pscustomobject]@{ Name = $process.ProcessName; Id = [int] $process.Id; CPU = $cpu; Memory = [long] $process.WorkingSet64 }
    }
}

function Stop-LambekProcess {
    <#
    .SYNOPSIS
        Stops processes, each named by its id or by its name. Never a process of the system itself, nor the one Lambek
        runs in. -WhatIf says which ones without stopping them.
    .EXAMPLE
        Stop-LambekProcess -Target notepad -WhatIf
    .EXAMPLE
        Stop-LambekProcess -Target 4242
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        # Ids (digits) or names of processes
        [Parameter(Mandatory)]
        [string[]] $Target
    )

    $ids = @($Target | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int] $_ })
    $names = @($Target | Where-Object { $_ -notmatch '^\d+$' })
    $found = @(Get-LambekProcess | Where-Object { $_.Id -in $ids -or $_.Name -in $names })
    if ($found.Count -eq 0) { throw "There is no such process on this system ($($Target -join ', '))." }
    foreach ($process in $found) {
        if ($process.Id -le 4 -or $process.Id -eq $PID -or $process.Name -in $script:Vital) {
            throw "Lambek does not stop $($process.Name) ($($process.Id)): the system or Lambek itself needs it."
        }
    }
    foreach ($process in $found) {
        if ($PSCmdlet.ShouldProcess("$($process.Name) ($($process.Id))", 'Stop the process')) {
            Stop-Process -Id $process.Id -Force -ErrorAction Stop -WhatIf:$false
        }
        $process
    }
}

function Get-LambekSystemLog {
    <#
    .SYNOPSIS
        The last entries of the system log: errors only by default, or warnings too.
    .PARAMETER Count
        How many entries, the last ones first.
    .PARAMETER Level
        Error (errors only), Warning (errors and warnings) or All.
    .EXAMPLE
        Get-LambekSystemLog -Count 20 -Level Warning
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateRange(1, 1000)]
        [int] $Count = 20,

        [ValidateSet('Error', 'Warning', 'All')]
        [string] $Level = 'Error'
    )

    if ($IsWindows) {
        $filter = @{ LogName = 'System' }
        if ($Level -eq 'Error') { $filter['Level'] = 1, 2 }
        elseif ($Level -eq 'Warning') { $filter['Level'] = 1, 2, 3 }
        foreach ($entry in @(Get-WinEvent -FilterHashtable $filter -MaxEvents $Count -ErrorAction SilentlyContinue)) {
            [pscustomobject]@{ Time = $entry.TimeCreated; Level = $(if ($entry.Level -le 2) { 'Error' } elseif ($entry.Level -eq 3) { 'Warning' } else { 'Information' }); Source = $entry.ProviderName; Message = Get-LambekFirstLine -Text $entry.Message }
        }
        return
    }
    if (Test-LambekSystemd) {
        $arguments = @('-n', [string] $Count, '-o', 'json', '--no-pager', '-r')
        if ($Level -eq 'Error') { $arguments += '-p', 'err' }
        elseif ($Level -eq 'Warning') { $arguments += '-p', 'warning' }
        foreach ($line in @(Invoke-LambekProgram -Name 'journalctl' -Arguments $arguments)) {
            if (-not $line.StartsWith('{')) { continue }
            $entry = $line | ConvertFrom-Json -AsHashtable
            $priority = [int] $entry['PRIORITY']
            $message = $entry['MESSAGE']
            if ($message -isnot [string]) { $message = '(binary)' }
            [pscustomobject]@{
                Time    = [datetime]::new(1970, 1, 1, 0, 0, 0, [System.DateTimeKind]::Utc).AddTicks(10 * [long] $entry['__REALTIME_TIMESTAMP']).ToLocalTime()
                Level   = $(if ($priority -le 3) { 'Error' } elseif ($priority -eq 4) { 'Warning' } else { 'Information' })
                Source  = [string] $entry['SYSLOG_IDENTIFIER']
                Message = Get-LambekFirstLine -Text $message
            }
        }
        return
    }
    # (without systemd: the last lines of the system log file, an error or a warning by the words it uses)
    $file = @('/var/log/syslog', '/var/log/messages') | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $file) { throw 'This system keeps no system log Lambek can read (no journal, no /var/log/syslog).' }
    $rows = foreach ($line in @(Get-Content -LiteralPath $file -Tail 5000)) {
        $kind = $(if ($line -match '(?i)\b(error|err|fail(ed|ure)?|crit(ical)?|emerg|alert)\b') { 'Error' } elseif ($line -match '(?i)\bwarn(ing)?\b') { 'Warning' } else { 'Information' })
        if ($Level -eq 'Error' -and $kind -ne 'Error') { continue }
        if ($Level -eq 'Warning' -and $kind -eq 'Information') { continue }
        $source = $(if ($line -match '^\S+\s+\S+\s+\S+\s+(?<host>\S+)\s+(?<source>[^:\[]+)') { $Matches['source'] } else { '' })
        [pscustomobject]@{ Time = $null; Level = $kind; Source = $source; Message = Get-LambekFirstLine -Text $line }
    }
    # (the last ones first, as the journal gives them)
    $rows = @(@($rows) | Select-Object -Last $Count)
    for ($i = $rows.Count - 1; $i -ge 0; $i--) { $rows[$i] }
}

function Get-LambekFirstLine {
    # The first line of a message, at most 200 characters
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] [string] $Text)

    $line = ([string] $Text -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 1)
    if (-not $line) { return '' }
    $line = $line.Trim()
    if ($line.Length -gt 200) { return $line.Substring(0, 197) + '...' }
    return $line
}

Export-ModuleMember -Function Get-LambekDisk, Get-LambekService, Start-LambekService, Stop-LambekService, Restart-LambekService, Get-LambekProcess, Stop-LambekProcess, Get-LambekSystemLog
