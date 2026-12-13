#Requires -Version 7.2
<#
.SYNOPSIS
    Sets up the endpoint of Lambek on this Linux server: a user that can sign in over SSH with one key and can only
    run the Lambek endpoint.
.DESCRIPTION
    Run once, as root, on the server itself (sudo pwsh). Usually started by tools/Install-LambekEndpoint.ps1.
    1. makes the system user of this server in the inventory (lambek by default), with no password;
    2. copies the module LambekEndpoint to /usr/local/share/powershell/Modules and the endpoint script to
       /usr/local/lib/lambek, both owned by root;
    3. writes the settings of this server (/etc/lambek/endpoint.psd1): the Roots, the Protected folders and the Trash
       of its entry in the inventory; only root may change them;
    4. lets the given public key sign in as that user, and nothing else (authorized_keys with "restrict");
    5. writes /etc/ssh/sshd_config.d/lambek.conf: for that user, key only, no terminal, no forwarding, and
       ForceCommand: whatever the client asks, sshd runs the endpoint; the port of the inventory is added when sshd
       does not listen on it yet;
    6. with Elevated = $true in the inventory: /etc/sudoers.d/lambek lets that user run the endpoint, and only the
       endpoint, as root (checked with visudo first);
    7. checks the whole sshd configuration (sshd -t) and restarts sshd.
    With -Remove, the key, the sshd and sudo rules, the module and the script are taken away; the user (who then
    cannot sign in), the settings and the trash are kept (the trash may hold files to bring back). -WhatIf shows every change without making it.
.PARAMETER Name
    The name of this server in the inventory, like LNX01.
.PARAMETER Inventory
    The inventory to read this server from. On WSL, the Windows one is under /mnt/c/Users/<you>/AppData/Local/Lambek.
.PARAMETER PublicKeyFile
    The public key of the machine Lambek runs on (its .pub file), allowed to sign in as the Lambek user.
.PARAMETER Remove
    Takes the endpoint away.
.EXAMPLE
    sudo pwsh ./tools/Install-LambekLinuxEndpoint.ps1 -Name LNX01 -Inventory ./servers.example.psd1 -PublicKeyFile /mnt/c/Users/amin/.ssh/id_ed25519.pub -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z][A-Za-z0-9-]{0,14}$')]
    [string] $Name,

    [string] $Inventory = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Lambek/servers.psd1'),

    [string] $PublicKeyFile,

    [switch] $Remove
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($IsWindows) { throw 'This sets up the endpoint of a Linux server; run tools/Install-LambekEndpoint.ps1 on Windows.' }
if ((& id -u) -ne '0') { throw 'Run this as root: sudo pwsh ./tools/Install-LambekEndpoint.ps1 ...' }
foreach ($tool in 'sshd', 'useradd', 'visudo') {
    if (-not (Get-Command $tool -CommandType Application -ErrorAction SilentlyContinue)) {
        throw "$tool is missing on this server. Install it first (on Debian or Kali: apt install openssh-server sudo)."
    }
}

$pwsh = (Get-Process -Id $PID).Path
$moduleTarget = '/usr/local/share/powershell/Modules/LambekEndpoint'
$scriptFolder = '/usr/local/lib/lambek'
$scriptPath = "$scriptFolder/lambek-endpoint.ps1"
$settingsPath = '/etc/lambek/endpoint.psd1'
$sshdRule = '/etc/ssh/sshd_config.d/lambek.conf'
$sudoRule = '/etc/sudoers.d/lambek'

# Runs a program and stops with its own words when it fails
function Invoke-Tool {
    param([string] $Command, [string[]] $Arguments)
    $output = & $Command @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "$Command $($Arguments -join ' ') failed: $($output -join ' ')" }
    return $output
}

# sshd reads its new rules only when it starts again: with systemd when it runs, with the service script otherwise (WSL)
function Restart-Sshd {
    [CmdletBinding(SupportsShouldProcess)]
    param()
    if (-not $PSCmdlet.ShouldProcess('sshd', 'Restart')) { return }
    $systemd = (Test-Path -LiteralPath '/run/systemd/system')
    if ($systemd) { Invoke-Tool -Command 'systemctl' -Arguments @('restart', 'ssh') | Out-Null }
    else { Invoke-Tool -Command 'service' -Arguments @('ssh', 'restart') | Out-Null }
}

if ($Remove) {
    # The key goes too: without the sshd rule, it would sign in as an ordinary user. The user is the one the rule names
    $paths = @($sshdRule, $sudoRule, $scriptFolder, $moduleTarget)
    $named = $(if (Test-Path -LiteralPath $sshdRule) { Select-String -LiteralPath $sshdRule -Pattern '^Match User (\S+)$' | Select-Object -First 1 })
    if ($named) {
        $entry = & getent passwd $named.Matches[0].Groups[1].Value
        if ($LASTEXITCODE -eq 0) { $paths = @("$($entry.Split(':')[5])/.ssh/authorized_keys") + $paths }
    }
    foreach ($path in $paths) {
        if ((Test-Path -LiteralPath $path) -and $PSCmdlet.ShouldProcess($path, 'Remove')) { Remove-Item -LiteralPath $path -Recurse -Force }
    }
    Restart-Sshd
    if ($WhatIfPreference) { Write-Output 'Nothing was changed (-WhatIf).'; return }
    Write-Output 'The endpoint and its key are gone. Kept: the user (it cannot sign in), /etc/lambek (settings) and the trash.'
    return
}

# This server in the inventory, checked as Lambek checks it
# (Loading Lambek only reads; under -WhatIf it would also skip writing its compiled code, so -WhatIf is off for it)
$asked = $WhatIfPreference
$WhatIfPreference = $false
Import-Module (Join-Path $PSScriptRoot '../engine/Lambek/Lambek.psd1') -Force
$WhatIfPreference = $asked
$server = Get-LambekServer -Name $Name -Path $Inventory -ErrorAction Stop
if ($server.System -ne 'Linux') { throw "$Name is a $($server.System) server in the inventory; this sets up a Linux server." }
if (-not $PublicKeyFile) { throw 'Name the public key of the machine Lambek runs on, with -PublicKeyFile (its .pub file).' }
$key = (Get-Content -LiteralPath $PublicKeyFile -Raw).Trim()
if ($key -notmatch '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp\d+) [A-Za-z0-9+/=]+( [^\r\n]*)?$') {
    throw "$PublicKeyFile does not hold one SSH public key (a line like ssh-ed25519 AAAA... name)."
}
$user = $server.User
$userHome = "/var/lib/lambek/$user"
$command = "$pwsh -NoLogo -NoProfile -NonInteractive -File $scriptPath"
if ($server.Elevated) { $command = "/usr/bin/sudo -n $command" }

# 1. The user: a system account, no password, its home outside /home
$exists = $false
& id $user *> $null
if ($LASTEXITCODE -eq 0) { $exists = $true }
if (-not $exists -and $PSCmdlet.ShouldProcess($user, 'Make the system user')) {
    Invoke-Tool -Command 'useradd' -Arguments @('--system', '--create-home', '--home-dir', $userHome, '--shell', '/bin/sh', $user) | Out-Null
    Invoke-Tool -Command 'passwd' -Arguments @('--lock', $user) | Out-Null
}
if ($exists) { $userHome = (Invoke-Tool -Command 'getent' -Arguments @('passwd', $user)).Split(':')[5] }

# 2. The module and the endpoint script, owned by root: the user can run them, never change them
if ($PSCmdlet.ShouldProcess($moduleTarget, 'Copy the module LambekEndpoint and the endpoint script')) {
    New-Item -ItemType Directory -Path $moduleTarget, $scriptFolder -Force | Out-Null
    Copy-Item -Path (Join-Path $PSScriptRoot '../endpoint/LambekEndpoint/*') -Destination $moduleTarget -Recurse -Force
    # (with the functions of the system pack, which only the steps of a plan may call: disks, services, processes)
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot '../dsl/system/LambekSystem.psm1') -Destination $moduleTarget -Force
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot '../endpoint/lambek-endpoint.ps1') -Destination $scriptPath -Force
    Invoke-Tool -Command 'chown' -Arguments @('-R', 'root:root', $moduleTarget, $scriptFolder) | Out-Null
    Invoke-Tool -Command 'chmod' -Arguments @('-R', 'u=rwX,go=rX', $moduleTarget, $scriptFolder) | Out-Null
}

# 3. The settings of this server, and its folders: a new folder belongs to the Lambek user; a folder already there
#    is never taken over, Lambek only says when its user cannot write in it
$owner = $(if ($server.Elevated) { 'root' } else { $user })
if ($PSCmdlet.ShouldProcess($settingsPath, "Write the folders of $Name")) {
    foreach ($folder in @($server.Roots) + $server.Trash) {
        if (-not (Test-Path -LiteralPath $folder)) {
            New-Item -ItemType Directory -Path $folder -Force | Out-Null
            Invoke-Tool -Command 'chown' -Arguments @("${owner}:", $folder) | Out-Null
        }
    }
    Invoke-Tool -Command 'chmod' -Arguments @('700', $server.Trash) | Out-Null
    New-Item -ItemType Directory -Path (Split-Path -Path $settingsPath -Parent) -Force | Out-Null
    $quote = { param($text) "'" + ($text -replace "'", "''") + "'" }
    $lines = @(
        '# The settings of the Lambek endpoint on this server, written by tools/Install-LambekEndpoint.ps1'
        '@{'
        "    Roots     = $((@($server.Roots) | ForEach-Object { & $quote $_ }) -join ', ')"
        "    Protected = @($((@($server.Protected) | ForEach-Object { & $quote $_ }) -join ', '))"
        "    Trash     = $(& $quote $server.Trash)"
        '}'
    )
    Set-Content -LiteralPath $settingsPath -Value $lines -Encoding utf8NoBOM
    Invoke-Tool -Command 'chown' -Arguments @('root:root', $settingsPath) | Out-Null
    Invoke-Tool -Command 'chmod' -Arguments @('644', $settingsPath) | Out-Null
}

# 4. The one key that may sign in as that user, with "restrict": no terminal, no forwarding of any kind
if ($PSCmdlet.ShouldProcess("$userHome/.ssh/authorized_keys", 'Allow the key of the machine Lambek runs on')) {
    New-Item -ItemType Directory -Path "$userHome/.ssh" -Force | Out-Null
    Set-Content -LiteralPath "$userHome/.ssh/authorized_keys" -Value "restrict $key" -Encoding utf8NoBOM
    Invoke-Tool -Command 'chown' -Arguments @('-R', "${user}:", "$userHome/.ssh") | Out-Null
    Invoke-Tool -Command 'chmod' -Arguments @('700', "$userHome/.ssh") | Out-Null
    Invoke-Tool -Command 'chmod' -Arguments @('600', "$userHome/.ssh/authorized_keys") | Out-Null
}

# 5. The sshd rule: for that user, the endpoint and nothing else. The port is added only when sshd does not listen on
#    it yet (a port written twice would stop sshd)
if ($PSCmdlet.ShouldProcess($sshdRule, 'Write the sshd rule (key only, ForceCommand)')) {
    # sshd reads its configuration only with its runtime folder, missing where it never started (a new WSL)
    if (-not (Test-Path -LiteralPath '/run/sshd')) { New-Item -ItemType Directory -Path '/run/sshd' | Out-Null }
    $before = $(if (Test-Path -LiteralPath $sshdRule) { Get-Content -LiteralPath $sshdRule -Raw } else { $null })
    $rule = [System.Collections.Generic.List[string]]::new()
    $rule.Add('# The Lambek endpoint, written by tools/Install-LambekEndpoint.ps1')
    # The ports this rule already added are kept (sshd listens on them because of it); else they are worked out
    $ownPorts = @(if ($before) { $before -split "`r?`n" | Where-Object { $_ -match '^Port \d+$' } })
    if ($ownPorts.Count -gt 0) { foreach ($line in $ownPorts) { $rule.Add($line) } }
    else {
        $ports = @(Invoke-Tool -Command 'sshd' -Arguments @('-T') | Where-Object { $_ -match '^port ' } | ForEach-Object { ($_ -split ' ')[1] })
        if ($ports -notcontains [string] $server.Port) {
            # sshd keeps its usual port when it was not written in its own configuration
            if (-not (Select-String -Path '/etc/ssh/sshd_config' -Pattern '^\s*Port\s' -Quiet)) { $rule.Add('Port 22') }
            $rule.Add("Port $($server.Port)")
        }
    }
    foreach ($line in @(
            "Match User $user"
            '    AuthenticationMethods publickey'
            '    PasswordAuthentication no'
            '    KbdInteractiveAuthentication no'
            '    PermitTTY no'
            '    AllowTcpForwarding no'
            '    AllowAgentForwarding no'
            '    X11Forwarding no'
            '    PermitTunnel no'
            "    ForceCommand $command")) { $rule.Add($line) }
    Set-Content -LiteralPath $sshdRule -Value $rule -Encoding utf8NoBOM
    # Checked twice before sshd starts again: the whole configuration is valid, and the rule is the one sshd applies
    # to the Lambek user (it is not when the main configuration does not include sshd_config.d)
    $problem = $null
    $checked = & sshd -t 2>&1
    if ($LASTEXITCODE -ne 0) { $problem = "sshd refuses the new rule: $($checked -join ' ')" }
    else {
        $applied = @(& sshd -T -C "user=$user,host=localhost,addr=127.0.0.1" 2>&1 | Where-Object { $_ -like 'forcecommand *' })
        if ($applied.Count -eq 0 -or $applied[0] -notlike "*$scriptPath*") {
            $problem = 'sshd does not read /etc/ssh/sshd_config.d: add the line "Include /etc/ssh/sshd_config.d/*.conf" at the top of /etc/ssh/sshd_config, then run this again.'
        }
    }
    if ($problem) {
        if ($null -eq $before) { Remove-Item -LiteralPath $sshdRule } else { Set-Content -LiteralPath $sshdRule -Value $before -NoNewline }
        throw "$problem Nothing was kept."
    }
}

# 6. Root only when the inventory says so, and then for the endpoint only
if ($server.Elevated) {
    if ($PSCmdlet.ShouldProcess($sudoRule, 'Let the Lambek user run the endpoint, and only the endpoint, as root')) {
        $temporary = "$sudoRule.new"
        Set-Content -LiteralPath $temporary -Value "# Written by tools/Install-LambekEndpoint.ps1`n$user ALL=(root) NOPASSWD: $pwsh -NoLogo -NoProfile -NonInteractive -File $scriptPath" -Encoding utf8NoBOM
        Invoke-Tool -Command 'chmod' -Arguments @('440', $temporary) | Out-Null
        try { Invoke-Tool -Command 'visudo' -Arguments @('-cf', $temporary) | Out-Null }
        catch { Remove-Item -LiteralPath $temporary; throw }
        Move-Item -LiteralPath $temporary -Destination $sudoRule -Force
    }
}
elseif ((Test-Path -LiteralPath $sudoRule) -and $PSCmdlet.ShouldProcess($sudoRule, 'Remove (Elevated is not set)')) {
    Remove-Item -LiteralPath $sudoRule
}

# 7. sshd with its new rules
Restart-Sshd

if ($WhatIfPreference) { Write-Output 'Nothing was changed (-WhatIf).'; return }

# Folders already there that the Lambek user cannot write in: said, never changed
if (-not $server.Elevated) {
    foreach ($folder in $server.Roots) {
        & runuser -u $user -- test -w $folder
        if ($LASTEXITCODE -ne 0) { Write-Warning "$user cannot write in ${folder}: Lambek can read there, not delete or move. Give it write access, or set Elevated = `$true for $Name." }
    }
}
Write-Output "The Lambek endpoint is ready on $Name, port $($server.Port), user $user."
