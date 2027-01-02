function Invoke-LambekSandbox {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Script,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]] $Commands,

        # Modules whose functions the script may call (those of its pack), and the system programs only these
        # functions may run
        [string[]] $Modules = @(),

        [string[]] $Programs = @(),

        [switch] $Simulate,

        [ValidateRange(1, 3600)]
        [int] $TimeoutSeconds = 60
    )

    # Normal session with the standard modules
    $session = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault2()
    $session.LanguageMode = [System.Management.Automation.PSLanguageMode]::ConstrainedLanguage
    $session.ImportPSModule([string[]] @('Microsoft.PowerShell.Management', 'Microsoft.PowerShell.Utility'))
    # (the system log of Windows is read with Get-WinEvent, of this module; hidden from the script like the rest. And
    # CimCmdlets, which Pester needs to start on Windows: without it, it looks for "uname", which Git for Windows puts
    # on the path as uname.exe, and refuses to load)
    if ($IsWindows -and $Modules.Count -gt 0) { $session.ImportPSModule([string[]] @('Microsoft.PowerShell.Diagnostics', 'CimCmdlets')) }
    if ($Modules.Count -gt 0) { $session.ImportPSModule([string[]] $Modules) }

    # No external programs and no script files
    $blocked = @($session.Commands | Where-Object {
            $_ -is [System.Management.Automation.Runspaces.SessionStateApplicationEntry] -or
            $_ -is [System.Management.Automation.Runspaces.SessionStateScriptEntry]
        })
    foreach ($entry in $blocked) {
        $session.Commands.Remove($entry.Name, $entry.GetType())
    }
    # ...except the programs of the pack, which only its functions can run: private, the script itself cannot
    foreach ($program in $Programs) {
        $found = Get-Command -Name $program -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $found) { continue }
        $entry = [System.Management.Automation.Runspaces.SessionStateApplicationEntry]::new($found.Source)
        $entry.Visibility = [System.Management.Automation.SessionStateEntryVisibility]::Private
        $session.Commands.Add($entry)
    }

    # Preferences
    $variables = @{
        WhatIfPreference              = [bool] $Simulate
        ConfirmPreference             = 'None'
        ErrorActionPreference         = 'Stop'
        PSModuleAutoLoadingPreference = 'None'
    }
    foreach ($key in $variables.Keys) {
        $session.Variables.Add([System.Management.Automation.Runspaces.SessionStateVariableEntry]::new($key, $variables[$key], ''))
    }

    # Run with a time limit
    $runspace = [runspacefactory]::CreateRunspace($session)
    $powershell = [powershell]::Create()
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    try {
        $errorMessage = $null
        $output = @()
        try {
            $runspace.Open()

            # Hide every command outside the list
            $allCommands = $runspace.SessionStateProxy.InvokeCommand.GetCommands('*', 'Alias, Function, Filter, Cmdlet', $true)
            foreach ($command in $allCommands) {
                if ($command.Name -notin $Commands) {
                    $command.Visibility = [System.Management.Automation.SessionStateEntryVisibility]::Private
                }
            }

            $powershell.Runspace = $runspace
            [void] $powershell.AddScript($Script)

            $async = $powershell.BeginInvoke()
            if (-not $async.AsyncWaitHandle.WaitOne($TimeoutSeconds * 1000)) {
                $powershell.Stop()
                $errorMessage = "The script did not finish within $TimeoutSeconds seconds."
            }
            else {
                $output = @($powershell.EndInvoke($async))
            }
        }
        catch {
            $errorMessage = $_.Exception.InnerException.Message
            if (-not $errorMessage) { $errorMessage = $_.Exception.Message }
        }

        if (-not $errorMessage -and $powershell.Streams.Error.Count -gt 0) {
            $errorMessage = $powershell.Streams.Error[0].ToString()
        }
        if ($errorMessage) {
            $errorMessage = $errorMessage -replace '^The running command stopped because .*? is set to Stop: ', ''
        }

        # Items the script worked on
        $items = $null
        # Folders a listing could not open (the templates collect them in $unread instead of stopping): what could
        # not be found still stops the step, what could not be read is said next to the result
        $unread = @()
        if ($runspace.RunspaceStateInfo.State -eq 'Opened') {
            $items = $runspace.SessionStateProxy.GetVariable('items')
            foreach ($record in @($runspace.SessionStateProxy.GetVariable('unread'))) {
                if ($record -isnot [System.Management.Automation.ErrorRecord]) { continue }
                if ($record.CategoryInfo.Category -eq 'ObjectNotFound') {
                    if (-not $errorMessage) { $errorMessage = $record.ToString() }
                    continue
                }
                $unread += "$($record.TargetObject)"
            }
        }

        return [pscustomobject]@{
            Succeeded = $null -eq $errorMessage
            Error     = $errorMessage
            Output    = $output
            Items     = @(foreach ($item in $items) { if ($null -ne $item) { $item } })
            Unread    = @($unread | Where-Object { $_ } | Sort-Object -Unique)
            Duration  = $stopwatch.Elapsed
        }
    }
    finally {
        $powershell.Dispose()
        $runspace.Dispose()
    }
}
