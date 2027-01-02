#Requires -Version 7.2
Set-StrictMode -Version Latest

# The endpoint of Lambek on a server: the only thing a Lambek session may run there (JEA on Windows, ForceCommand of
# SSH on Linux). It trusts nothing it receives: every script is checked again here, with this server's own list of
# commands and its own folders, then run in a closed runspace (ConstrainedLanguage, only those commands). It does not
# need Lambek itself: this module is all a server holds.

# (In a JEA session, Measure-Object and Select-Object are replaced by cut-down functions of the same name, without
# -Sum or -First: this module calls the real ones by their full name, Microsoft.PowerShell.Utility\...)

# The commands a script may use here: the commands of the files pack, and the functions of the system pack
$script:EndpointCommands = @(
    'Get-ChildItem', 'Where-Object', 'Get-Date', 'Select-Object', 'Remove-Item', 'Copy-Item', 'Move-Item', 'Rename-Item',
    'New-Item', 'Sort-Object', 'Join-Path', 'Split-Path', 'Out-Null',
    'Get-LambekDisk', 'Get-LambekService', 'Start-LambekService', 'Stop-LambekService', 'Restart-LambekService',
    'Get-LambekProcess', 'Stop-LambekProcess', 'Get-LambekSystemLog',
    'Get-LambekDeletedFile', 'Restore-LambekDeletedFile'
)

# The functions of the system pack (disks, services, processes, system log), and the system programs only they may
# run: a script never sees these programs. The module is installed next to this one; in the repository, it is the
# one of the pack
$script:SystemModule = @(
    (Join-Path $PSScriptRoot 'LambekSystem.psm1'),
    (Join-Path $PSScriptRoot '../../dsl/system/LambekSystem.psm1')
) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Microsoft.PowerShell.Utility\Select-Object -First 1
# The way back of a deletion (LambekTrash.psm1, next to this module)
$script:TrashModule = Join-Path $PSScriptRoot 'LambekTrash.psm1'
$script:SystemPrograms = @('df', 'systemctl', 'service', 'journalctl')

# What a row of the system pack may say, in this order; anything else it holds is not sent
$script:RowFields = @('Name', 'Description', 'Status', 'Id', 'CPU', 'Memory', 'Size', 'Used', 'Free', 'UsedPercent', 'Time', 'Level', 'Source', 'Message')

function Invoke-LambekEndpoint {
    <#
    .SYNOPSIS
        Simulates or runs the steps of a Lambek plan on this server, and says what they touch.
    .DESCRIPTION
        The request is JSON: { "Mode": "Simulate" | "Run", "Steps": [ { "Step": 1, "Script": "..." } ],
        "Expected": "<fingerprint of the simulation that was approved>" }. The answer is JSON too: the status, and
        for each step what it touched (at most 200 items named) and why it failed.
        A step is refused when its script uses a command that is not allowed here, names a folder outside this
        server's Roots (or its trash), or names a protected folder; the files of protected folders are taken out of
        every selection before anything runs. A run first simulates again: when the files are no longer those that
        were approved, nothing runs.
    .PARAMETER Request
        The request, as JSON.
    .PARAMETER ConfigPath
        This server's settings; by default C:\ProgramData\Lambek\endpoint.psd1 or /etc/lambek/endpoint.psd1.
    .EXAMPLE
        Invoke-LambekEndpoint -Request '{"Mode":"Simulate","Steps":[{"Step":1,"Script":"$items = Get-ChildItem -LiteralPath ''C:\\LambekLab'' -File"}]}'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateLength(2, 1000000)]
        [string] $Request,

        [string] $ConfigPath = (Get-LambekEndpointConfigPath)
    )

    try {
        $config = Read-LambekEndpointConfig -Path $ConfigPath
        $asked = $Request | ConvertFrom-Json -AsHashtable
        if ($asked -isnot [hashtable] -or $asked['Mode'] -notin 'Simulate', 'Run' -or $asked['Steps'] -isnot [System.Collections.IList]) {
            throw 'The request needs a Mode (Simulate or Run) and a list of Steps.'
        }

        # Every step is checked before any runs
        $steps = @(foreach ($item in $asked['Steps']) {
                $script = [string] $item['Script']
                $problem = Test-LambekEndpointScript -Script $script -Config $config
                if ($problem) { throw "Step $($item['Step']) is refused on this server: $problem" }
                [pscustomobject]@{ Step = [int] $item['Step']; Script = Add-LambekProtectedFilter -Script $script -Config $config }
            })

        # What the steps would touch, now
        $simulated = @(foreach ($step in $steps) { Invoke-LambekEndpointStep -Step $step -Config $config -Simulate })
        $fingerprint = Get-LambekEndpointFingerprint -Results $simulated
        if ($asked['Mode'] -eq 'Simulate') {
            $status = if (@($simulated | Where-Object Status -ne 'Ready').Count -gt 0) { 'Failed' } else { 'Ready' }
            return ConvertTo-LambekEndpointAnswer -Status $status -Results $simulated -Fingerprint $fingerprint
        }

        # A run: only on the files that were approved, in order, stopping at the first failure
        if ($fingerprint -ne [string] $asked['Expected']) {
            return ConvertTo-LambekEndpointAnswer -Status 'Refused' -Results @() -Fingerprint $fingerprint -Reason 'The files changed since the approval. Simulate and approve again.'
        }
        $done = [System.Collections.Generic.List[object]]::new()
        $status = 'Completed'
        foreach ($step in $steps) {
            if ($status -ne 'Completed') { $done.Add([pscustomobject]@{ Step = $step.Step; Status = 'Skipped'; Items = @(); Error = $null }); continue }
            $result = Invoke-LambekEndpointStep -Step $step -Config $config
            if ($result.Status -ne 'Ready') { $status = 'Failed' } else { $result.Status = 'Completed' }
            $done.Add($result)
        }
        return ConvertTo-LambekEndpointAnswer -Status $status -Results $done.ToArray() -Fingerprint $fingerprint
    }
    catch {
        return ConvertTo-LambekEndpointAnswer -Status 'Refused' -Results @() -Fingerprint '' -Reason $_.Exception.Message
    }
}

function Get-LambekEndpointConfigPath {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    if ($env:LAMBEK_ENDPOINT_CONFIG) { return $env:LAMBEK_ENDPOINT_CONFIG }
    if ($IsWindows) { return (Join-Path $env:ProgramData 'Lambek\endpoint.psd1') }
    return '/etc/lambek/endpoint.psd1'
}

function Read-LambekEndpointConfig {
    # This server's own settings: the only folders Lambek may work in here, those never touched, and its trash
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "This server has no Lambek settings ($Path)." }
    $data = Import-PowerShellDataFile -LiteralPath $Path
    $roots = @($data['Roots'] | Where-Object { $_ } | ForEach-Object { ([string] $_).TrimEnd('\', '/') })
    $trash = ([string] $data['Trash']).TrimEnd('\', '/')
    if ($roots.Count -eq 0 -or -not $trash) { throw "The Lambek settings of this server need Roots and a Trash ($Path)." }
    return [pscustomobject]@{
        Roots     = $roots
        Protected = @($data['Protected'] | Where-Object { $_ } | ForEach-Object { ([string] $_).TrimEnd('\', '/') })
        Trash     = $trash
        Windows   = [bool] $IsWindows
    }
}

function Test-LambekEndpointInside {
    # True when a path is a folder or inside it; Windows paths ignore case, Linux paths do not
    [CmdletBinding()]
    [OutputType([bool])]
    param([string] $Path, [string] $Folder, [bool] $Windows)

    $separator = if ($Windows) { '\' } else { '/' }
    $comparison = if ($Windows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    $Path = $Path.TrimEnd('\', '/')
    return $Path.Equals($Folder, $comparison) -or $Path.StartsWith($Folder + $separator, $comparison)
}

function Test-LambekEndpointScript {
    # Why a script cannot run on this server, or nothing when it can. The same rules as Lambek's own check (commands,
    # no method calls, no types, no scoped variables, no redirection), with this server's commands; and every full path
    # written in it must lead into this server's Roots or its trash, never into a protected folder or through ".."
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string] $Script,

        [Parameter(Mandatory)]
        [pscustomobject] $Config
    )

    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($Script, [ref] $tokens, [ref] $errors)
    if ($errors.Count -gt 0) { return "it cannot be read ($($errors[0].Message))." }

    $allowedTypes = 'timespan', 'System.TimeSpan', 'string', 'int', 'long', 'double', 'bool', 'datetime'
    $allowedStatic = 'timespan::FromSeconds', 'System.TimeSpan::FromSeconds'
    foreach ($node in $ast.FindAll({ $true }, $true)) {
        if ($node -is [System.Management.Automation.Language.CommandAst]) {
            $name = $node.GetCommandName()
            if ($node.InvocationOperator -ne 'Unknown' -or -not $name) { return 'it calls a command that is not named.' }
            if ($name -notin $script:EndpointCommands) { return "it uses $name, which is not allowed here." }
            # (a listing names its folder: without one, it would list where this endpoint happens to run)
            if ($name -eq 'Get-ChildItem' -and -not @($node.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -in 'LiteralPath', 'Path' })) {
                return 'it lists files without naming a folder.'
            }
        }
        elseif ($node -is [System.Management.Automation.Language.InvokeMemberExpressionAst]) {
            $member = "$($node.Expression.Extent.Text.Trim('[', ']'))::$($node.Member.Extent.Text)"
            if (-not $node.Static -or $member -notin $allowedStatic) { return 'it calls a method.' }
        }
        elseif ($node -is [System.Management.Automation.Language.MemberExpressionAst] -and $node.Static) {
            return 'it reads a static member.'
        }
        elseif ($node -is [System.Management.Automation.Language.TypeExpressionAst] -or $node -is [System.Management.Automation.Language.AttributeBaseAst]) {
            if ($node.TypeName.Name -notin $allowedTypes) { return "it uses the type $($node.TypeName.Name)." }
        }
        elseif ($node -is [System.Management.Automation.Language.VariableExpressionAst]) {
            $path = $node.VariablePath
            if ($path.DriveName -or $path.IsGlobal -or $path.IsScript -or $path.IsPrivate) { return 'it uses a scoped variable.' }
        }
        elseif ($node -is [System.Management.Automation.Language.FileRedirectionAst]) {
            return 'it writes to a file by redirection.'
        }
        elseif ($node -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
            $value = $node.Value
            $rooted = if ($Config.Windows) { $value -match '^[A-Za-z]:[\\/]|^\\\\' } else { $value.StartsWith('/') }
            # (a path given to a command must be a full one: a name alone would be found where this endpoint runs)
            $index = $(if ($node.Parent -is [System.Management.Automation.Language.CommandAst]) { $node.Parent.CommandElements.IndexOf($node) } else { -1 })
            if (-not $rooted -and $index -gt 0) {
                $before = $node.Parent.CommandElements[$index - 1]
                if ($before -is [System.Management.Automation.Language.CommandParameterAst] -and $before.ParameterName -in 'LiteralPath', 'Path', 'Destination') {
                    return "the path $value is not a full path."
                }
            }
            if (-not $rooted) { continue }
            if ($value -match '(^|[\\/])\.\.([\\/]|$)') { return "the path $value climbs out with '..'." }
            $places = @($Config.Roots) + @($Config.Trash)
            if (-not ($places | Where-Object { Test-LambekEndpointInside -Path $value -Folder $_ -Windows $Config.Windows })) {
                return "$value is not in a folder Lambek may work in here ($($Config.Roots -join ', '))."
            }
            if ($Config.Protected | Where-Object { Test-LambekEndpointInside -Path $value -Folder $_ -Windows $Config.Windows }) {
                return "$value is protected on this server."
            }
        }
        elseif ($node -is [System.Management.Automation.Language.ExpandableStringExpressionAst]) {
            return 'it builds a text from variables.'
        }
    }
    return $null
}

function Add-LambekProtectedFilter {
    # The files of the protected folders are taken out of what the script selects, right after its last selection
    # ("$items = ..."), so that nothing after it can touch them
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $Script,

        [Parameter(Mandatory)]
        [pscustomobject] $Config
    )

    if ($Config.Protected.Count -eq 0) { return $Script }
    $lines = [System.Collections.Generic.List[string]]::new([string[]] ($Script -split "`r?`n"))
    $last = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^\s*\$items\s*=') { $last = $i } }
    if ($last -lt 0) { return $Script }
    $separator = if ($Config.Windows) { '\' } else { '/' }
    foreach ($folder in $Config.Protected) {
        $quoted = ($folder + $separator) -replace "'", "''"
        $lines.Insert($last + 1, "`$items = `$items | Where-Object FullName -NotLike '$quoted*'")
    }
    return ($lines -join "`n")
}

function Invoke-LambekEndpointStep {
    # One step in a closed runspace: ConstrainedLanguage, only the allowed commands, every change pretended with
    # -WhatIf when it is simulated, at most a minute; what it touched is what it left in $items
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Step,

        [Parameter(Mandatory)]
        [pscustomobject] $Config,

        [switch] $Simulate
    )

    $session = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    $session.LanguageMode = [System.Management.Automation.PSLanguageMode]::ConstrainedLanguage
    $session.ImportPSModule([string[]] @('Microsoft.PowerShell.Management', 'Microsoft.PowerShell.Utility'))
    if ($script:SystemModule) {
        if ($IsWindows) { $session.ImportPSModule([string[]] @('Microsoft.PowerShell.Diagnostics')) }
        $session.ImportPSModule([string[]] @($script:SystemModule))
    }
    $session.ImportPSModule([string[]] @($script:TrashModule))
    # (the folders of this server, for the functions that check them: a constant, so no script can change them)
    $places = @{ Roots = @($Config.Roots); Protected = @($Config.Protected); Trash = $Config.Trash }
    $session.Variables.Add([System.Management.Automation.Runspaces.SessionStateVariableEntry]::new('LambekPlaces', $places, '', [System.Management.Automation.ScopedItemOptions] 'Constant, AllScope'))
    foreach ($entry in @($session.Commands | Where-Object { $_ -is [System.Management.Automation.Runspaces.SessionStateApplicationEntry] -or $_ -is [System.Management.Automation.Runspaces.SessionStateScriptEntry] })) {
        $session.Commands.Remove($entry.Name, $entry.GetType())
    }
    # (the programs of the system functions: private, only those functions can run them)
    foreach ($program in $script:SystemPrograms) {
        $found = Microsoft.PowerShell.Core\Get-Command -Name $program -CommandType Application -ErrorAction SilentlyContinue | Microsoft.PowerShell.Utility\Select-Object -First 1
        if (-not $found) { continue }
        $entry = [System.Management.Automation.Runspaces.SessionStateApplicationEntry]::new($found.Source)
        $entry.Visibility = [System.Management.Automation.SessionStateEntryVisibility]::Private
        $session.Commands.Add($entry)
    }
    foreach ($pair in @{ WhatIfPreference = [bool] $Simulate; ConfirmPreference = 'None'; ErrorActionPreference = 'Stop'; PSModuleAutoLoadingPreference = 'None' }.GetEnumerator()) {
        $session.Variables.Add([System.Management.Automation.Runspaces.SessionStateVariableEntry]::new($pair.Key, $pair.Value, ''))
    }
    $runspace = [runspacefactory]::CreateRunspace($session)
    $shell = [powershell]::Create()
    try {
        $failure = $null
        try {
            $runspace.Open()
            foreach ($command in $runspace.SessionStateProxy.InvokeCommand.GetCommands('*', 'Alias, Function, Filter, Cmdlet', $true)) {
                if ($command.Name -notin $script:EndpointCommands) { $command.Visibility = [System.Management.Automation.SessionStateEntryVisibility]::Private }
            }
            $shell.Runspace = $runspace
            [void] $shell.AddScript($Step.Script)
            $async = $shell.BeginInvoke()
            if (-not $async.AsyncWaitHandle.WaitOne(60000)) { $shell.Stop(); $failure = 'The step did not finish within 60 seconds.' }
            else { [void] $shell.EndInvoke($async) }
        }
        catch {
            $failure = $_.Exception.Message
            if ($_.Exception.InnerException) { $failure = $_.Exception.InnerException.Message }
        }
        if (-not $failure -and $shell.Streams.Error.Count -gt 0) { $failure = $shell.Streams.Error[0].ToString() }

        $items = @()
        if ($runspace.RunspaceStateInfo.State -eq 'Opened') { $items = @($runspace.SessionStateProxy.GetVariable('items') | Where-Object { $null -ne $_ }) }
        return [pscustomobject]@{
            Step   = $Step.Step
            Status = $(if ($failure) { 'Failed' } else { 'Ready' })
            Items  = @($items | ForEach-Object { ConvertTo-LambekEndpointItem -Item $_ })
            Error  = $failure
        }
    }
    finally {
        $shell.Dispose()
        $runspace.Dispose()
    }
}

function ConvertTo-LambekEndpointItem {
    # One item a step touched: a file by its path, its size and its time; a row of the system pack (a service, a
    # process, a disk, an entry of the log) by the fields it has among those a row may say, and its key: its name, its
    # state and its id, never what moves all the time (memory, free space)
    [CmdletBinding()]
    param([object] $Item)

    if ($Item.PSObject.Properties['FullName']) {
        $length = 0L
        if ($Item.PSObject.Properties['Length'] -and $Item.Length -is [long]) { $length = $Item.Length }
        return [pscustomobject]@{ FullName = [string] $Item.FullName; Length = $length; Ticks = $Item.LastWriteTimeUtc.Ticks; Key = $null; Fields = $null }
    }
    $fields = [ordered]@{}
    foreach ($name in $script:RowFields) {
        if ($Item.PSObject.Properties[$name]) {
            $value = $Item.$name
            if ($value -is [datetime]) { $value = $value.ToString('o') }
            $fields[$name] = $value
        }
    }
    $key = @(foreach ($name in 'Name', 'Status', 'Id') { if ($fields.Contains($name)) { "$name=$($fields[$name])" } }) -join '|'
    return [pscustomobject]@{ FullName = $null; Length = 0L; Ticks = 0L; Key = $key; Fields = $fields }
}

function Get-LambekEndpointFingerprint {
    # One hash for what the steps touch: every item with its size and its time, in order
    [CmdletBinding()]
    [OutputType([string])]
    param([object[]] $Results)

    $lines = @(foreach ($result in $Results) {
            foreach ($item in $result.Items) {
                if ($item.Fields) { "$($result.Step)|$($item.Key)" }
                else { "$($result.Step)|$($item.FullName)|$($item.Length)|$($item.Ticks)" }
            }
        }) | Sort-Object
    $bytes = [Text.Encoding]::UTF8.GetBytes(($lines -join "`n"))
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
}

function ConvertTo-LambekEndpointAnswer {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string] $Status,
        [object[]] $Results,
        [string] $Fingerprint,
        [string] $Reason
    )

    $answer = [ordered]@{
        Server      = [Environment]::MachineName
        Status      = $Status
        Reason      = $Reason
        Fingerprint = $Fingerprint
        Steps       = @(foreach ($result in $Results) {
                [ordered]@{
                    Step   = $result.Step
                    Status = $result.Status
                    Count = @($result.Items).Count
                    Bytes = [long] (@($result.Items | ForEach-Object Length) + @(0L) | Microsoft.PowerShell.Utility\Measure-Object -Sum).Sum
                    Items = @($result.Items | Microsoft.PowerShell.Utility\Select-Object -First 200 | ForEach-Object {
                            if ($_.Fields) { $_.Fields } else { [ordered]@{ FullName = $_.FullName; Length = $_.Length } }
                        })
                    Error = $result.Error
                }
            })
    }
    return ($answer | ConvertTo-Json -Depth 6 -Compress)
}

Export-ModuleMember -Function Invoke-LambekEndpoint
