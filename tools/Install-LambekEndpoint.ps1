#Requires -Version 7.2
<#
.SYNOPSIS
    Sets up the endpoint of Lambek on this server. On Windows: a JEA endpoint "Lambek" whose sessions can run
    Invoke-LambekEndpoint and nothing else. On Linux (sudo pwsh): see tools/Install-LambekLinuxEndpoint.ps1.
.DESCRIPTION
    Run once, in PowerShell 7 opened as administrator, on the server itself:
    1. turns PowerShell Remoting (WinRM) on for PowerShell 7, when it is not on yet;
    2. copies the module LambekEndpoint to C:\Program Files\PowerShell\Modules, with its role capability
       LambekOperator: the one function Invoke-LambekEndpoint is visible, nothing else;
    3. writes the settings of this server (C:\ProgramData\Lambek\endpoint.psd1): the Roots, the Protected folders and
       the Trash of its entry in the inventory; only administrators may change them;
    4. makes the local group "Lambek Operators" and puts the current user in it;
    5. registers the session configuration "Lambek": a restricted session (no language, only the visible function),
       run as a temporary virtual account, open to the members of that group only.
    With -Remove, the endpoint and the module are taken away; the settings and the trash are kept (the trash may
    hold files to bring back). -WhatIf shows every change without making it.
.PARAMETER Name
    The name of this server in the inventory, like WIN01.
.PARAMETER Inventory
    The inventory to read this server's folders from; by default servers.psd1 in the Lambek data folder.
.PARAMETER PublicKeyFile
    Linux only: the public key of the machine Lambek runs on, allowed to sign in as the Lambek user.
.PARAMETER Remove
    Takes the endpoint away.
.EXAMPLE
    sudo pwsh ./tools/Install-LambekEndpoint.ps1 -Name LNX01 -Inventory ./servers.example.psd1 -PublicKeyFile /mnt/c/Users/amin/.ssh/id_ed25519.pub
.EXAMPLE
    ./tools/Install-LambekEndpoint.ps1 -Name WIN01 -Inventory ./servers.example.psd1 -WhatIf
.EXAMPLE
    ./tools/Install-LambekEndpoint.ps1 -Name WIN01 -Inventory ./servers.example.psd1
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z][A-Za-z0-9-]{0,14}$')]
    [string] $Name,

    [string] $Inventory = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Lambek\servers.psd1'),

    # Linux only: the public key of the machine Lambek runs on (its .pub file)
    [string] $PublicKeyFile,

    [switch] $Remove
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# A Linux server has its own installer (SSH, ForceCommand, sudoers): the same command works on both systems
if (-not $IsWindows) {
    # -WhatIf goes on to that installer with the other parameters; left on here, it would also reach Lambek as it loads
    $WhatIfPreference = $false
    & (Join-Path $PSScriptRoot 'Install-LambekLinuxEndpoint.ps1') @PSBoundParameters
    return
}
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not ([Security.Principal.WindowsPrincipal]::new($identity)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this in PowerShell 7 opened as administrator.'
}

# Files that came from the internet (a zip from GitHub, a download) carry a mark that makes Windows refuse to run them
# when they are not signed; they are named, with the command that takes the mark away, before anything is changed
$repository = Split-Path -Path $PSScriptRoot -Parent
$marked = @(Get-ChildItem -LiteralPath (Join-Path $repository 'engine'), (Join-Path $repository 'endpoint'), (Join-Path $repository 'dsl'), $PSScriptRoot -Recurse -File -Include '*.ps1', '*.psm1', '*.psd1' |
        Where-Object { Get-Item -LiteralPath $_.FullName -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue })
if ($marked.Count -gt 0) {
    throw "$($marked.Count) file(s) of Lambek are marked as downloaded, and Windows will not run them (first: $($marked[0].FullName)). Take the mark away once, then run this again:`n  Get-ChildItem -LiteralPath '$repository' -Recurse -File | Unblock-File"
}

$moduleTarget = Join-Path $env:ProgramFiles 'PowerShell\Modules\LambekEndpoint'
$settingsFolder = Join-Path $env:ProgramData 'Lambek'
$settingsPath = Join-Path $settingsFolder 'endpoint.psd1'
$group = 'Lambek Operators'

if ($Remove) {
    $running = (Get-Service -Name 'WinRM').Status -eq 'Running'
    if ($running -and (Get-PSSessionConfiguration -Name 'Lambek' -ErrorAction SilentlyContinue) -and $PSCmdlet.ShouldProcess('Lambek', 'Unregister the JEA endpoint')) {
        Unregister-PSSessionConfiguration -Name 'Lambek' -Force
    }
    if ((Test-Path -LiteralPath $moduleTarget) -and $PSCmdlet.ShouldProcess($moduleTarget, 'Remove the module LambekEndpoint')) {
        Remove-Item -LiteralPath $moduleTarget -Recurse -Force
    }
    Write-Output "The endpoint is gone. Kept: $settingsFolder (settings and trash) and the group '$group'."
    return
}

# This server in the inventory, checked as Lambek checks it
# (Loading Lambek only reads; under -WhatIf it would also skip writing its compiled code, so -WhatIf is off for it)
$asked = $WhatIfPreference
$WhatIfPreference = $false
Import-Module (Join-Path $PSScriptRoot '../engine/Lambek/Lambek.psd1') -Force
$WhatIfPreference = $asked
$server = Get-LambekServer -Name $Name -Path $Inventory -ErrorAction Stop
if ($server.System -ne 'Windows') { throw "$Name is a $($server.System) server in the inventory; this sets up a Windows server." }
$trash = $server.Trash

# 1. PowerShell Remoting for PowerShell 7 (its endpoints are only read when WinRM runs: reading them with WinRM stopped
#    asks to start it, which -WhatIf must never do)
$remoting = $null
if ((Get-Service -Name 'WinRM').Status -eq 'Running') {
    try { $remoting = Get-PSSessionConfiguration -Name 'PowerShell.7' -ErrorAction Stop } catch { $remoting = $null }
}
if (-not $remoting -and $PSCmdlet.ShouldProcess('WinRM', 'Start WinRM and turn PowerShell Remoting on for PowerShell 7')) {
    Enable-PSRemoting -SkipNetworkProfileCheck -Force | Out-Null
}

# 2. The module (and the functions of the system pack), and its role: only Invoke-LambekEndpoint
if ($PSCmdlet.ShouldProcess($moduleTarget, 'Copy the module LambekEndpoint and its role LambekOperator')) {
    New-Item -ItemType Directory -Path (Join-Path $moduleTarget 'RoleCapabilities') -Force | Out-Null
    Copy-Item -Path (Join-Path $PSScriptRoot '../endpoint/LambekEndpoint/*') -Destination $moduleTarget -Recurse -Force
    # (with the functions of the system pack, which only the steps of a plan may call: disks, services, processes)
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot '../dsl/system/LambekSystem.psm1') -Destination $moduleTarget -Force
    New-PSRoleCapabilityFile -Path (Join-Path $moduleTarget 'RoleCapabilities\LambekOperator.psrc') `
        -Description 'Lambek: simulate and run the checked steps of a plan, nothing else.' `
        -ModulesToImport 'LambekEndpoint' -VisibleFunctions 'Invoke-LambekEndpoint'
}

# 3. The settings of this server: its folders from the inventory, its trash; only administrators may change them
if ($PSCmdlet.ShouldProcess($settingsPath, "Write the folders of $Name")) {
    New-Item -ItemType Directory -Path $trash -Force | Out-Null
    foreach ($root in $server.Roots) { New-Item -ItemType Directory -Path $root -Force | Out-Null }
    $quote = { param($text) "'" + ($text -replace "'", "''") + "'" }
    $lines = @(
        '# The settings of the Lambek endpoint on this server, written by tools/Install-LambekEndpoint.ps1'
        '@{'
        "    Roots     = $((@($server.Roots) | ForEach-Object { & $quote $_ }) -join ', ')"
        "    Protected = @($((@($server.Protected) | ForEach-Object { & $quote $_ }) -join ', '))"
        "    Trash     = $(& $quote $trash)"
        '}'
    )
    Set-Content -LiteralPath $settingsPath -Value $lines -Encoding utf8
    $acl = Get-Acl -LiteralPath $settingsFolder
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($rule in @(
            @('BUILTIN\Administrators', 'FullControl'),
            @('NT AUTHORITY\SYSTEM', 'FullControl'),
            @('BUILTIN\Users', 'ReadAndExecute'))) {
        $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($rule[0], $rule[1], 'ContainerInherit, ObjectInherit', 'None', 'Allow'))
    }
    Set-Acl -LiteralPath $settingsFolder -AclObject $acl
}

# 4. The group of the people who may use the endpoint, with the current user in it
if (-not (Get-LocalGroup -Name $group -ErrorAction SilentlyContinue) -and $PSCmdlet.ShouldProcess($group, 'Make the local group')) {
    New-LocalGroup -Name $group -Description 'May use the Lambek endpoint of this server.' | Out-Null
}
$members = @(Get-LocalGroupMember -Group $group -ErrorAction SilentlyContinue | ForEach-Object Name)
if ($members -notcontains $identity.Name -and $PSCmdlet.ShouldProcess($identity.Name, "Add to the group '$group'")) {
    Add-LocalGroupMember -Group $group -Member $identity.Name
}

# 5. The endpoint "Lambek": a restricted session as a virtual account, for that group, with that role only
if ($PSCmdlet.ShouldProcess('Lambek', 'Register the JEA endpoint')) {
    $file = Join-Path ([IO.Path]::GetTempPath()) 'Lambek.pssc'
    New-PSSessionConfigurationFile -Path $file -SessionType RestrictedRemoteServer -RunAsVirtualAccount `
        -Description 'Lambek: only Invoke-LambekEndpoint.' `
        -RoleDefinitions @{ "$env:COMPUTERNAME\$group" = @{ RoleCapabilities = 'LambekOperator' } }
    if (-not (Test-PSSessionConfigurationFile -Path $file)) { throw "The endpoint file is not valid: $file" }
    Register-PSSessionConfiguration -Name 'Lambek' -Path $file -Force | Out-Null
    Remove-Item -LiteralPath $file
}

if ($WhatIfPreference) { Write-Output 'Nothing was changed (-WhatIf).'; return }
Write-Output "The Lambek endpoint is ready on $Name. Try: Invoke-Command -ComputerName $($server.Address) -ConfigurationName Lambek -ScriptBlock { Get-Command }"
