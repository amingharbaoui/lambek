function Start-LambekHost {
    <#
    .SYNOPSIS
        Serves Lambek to the desktop app: one JSON request per line on standard input, one JSON response per line on standard output.
    .EXAMPLE
        Start-LambekHost -PackPath ./dsl/files, ./dsl/code, ./dsl/audit
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Starts a read loop and changes nothing by itself.')]
    [CmdletBinding()]
    param(
        [string[]] $PackPath = @(),

        [string] $AuditPath = $script:AuditPath,

        [string] $McpConfig = $script:Mcp.ConfigPath
    )

    # Packs
    foreach ($path in $PackPath) {
        Import-LambekPack -Path $path | Out-Null
    }
    Import-LambekUserPack

    # MCP tools from the cache, servers start when a tool runs
    $mcpError = $null
    try {
        Connect-LambekMcp -Path $McpConfig | Out-Null
    }
    catch {
        $script:Mcp.ConfigPath = $McpConfig
        $mcpError = $_.Exception.Message
    }

    # What the first message needs is read while the window opens
    Start-LambekLoading

    # UTF-8 in both directions, whatever the code page of the console
    $utf8 = [System.Text.UTF8Encoding]::new($false)
    $reader = [System.IO.StreamReader]::new([Console]::OpenStandardInput(), $utf8)
    $writer = [System.IO.StreamWriter]::new([Console]::OpenStandardOutput(), $utf8)
    $writer.AutoFlush = $true
    $script:HostWriter = $writer

    # Ready message (nothing about who uses the computer)
    $ready = [ordered]@{ event = 'ready'; version = (Get-Module Lambek).Version.ToString(); packs = @(Get-LambekPack | ForEach-Object { $_.Name }); mcpError = $mcpError }
    $writer.WriteLine(($ready | ConvertTo-Json -Compress))

    # Progress lines while a request runs: { "event": "progress", "id": 3, "stage": "Match", "step": 1, "percent": 40 }
    # (on servers, each one says where it is: { ..., "server": "LNX01", "state": "Working" }, then its answer and count)
    $script:ProgressHandler = {
        param($Stage, $Step, $Percent, $Types, $Server, $State, $Count)
        $progress = [ordered]@{ event = 'progress'; id = $script:HostRequestId; stage = $Stage; step = $Step; percent = $Percent }
        if ($Types) { $progress.types = $Types }
        if ($Server) {
            $progress.server = $Server
            $progress.state = $State
            if ($null -ne $Count -and $Count -ge 0) { $progress.count = $Count }
        }
        $line = $progress | ConvertTo-Json -Compress
        $script:HostWriter.WriteLine($line)
    }

    # One request per line until standard input closes; while none is waiting, the caches warm up. The app asks for what
    # its pages show as soon as Lambek is ready, one small request after the other: a piece of the warm-up may take
    # seconds, so none starts before the app has been quiet for a moment (longer the first time, the window opens)
    $quiet = 3000
    $warmUp = [System.Collections.Generic.Queue[object]]::new([object[]] @(Get-LambekWarmUp))
    while ($true) {
        $pending = $reader.ReadLineAsync()
        if ($warmUp.Count -gt 0) { [void] $pending.Wait($quiet) }
        $quiet = 250
        while (-not $pending.IsCompleted -and $warmUp.Count -gt 0) {
            Invoke-LambekWarmUpPiece -Piece $warmUp.Dequeue()
        }
        $line = $pending.GetAwaiter().GetResult()
        if ($null -eq $line) { break }
        if ([string]::IsNullOrWhiteSpace($line)) { continue }

        $response = Invoke-LambekHostRequest -Line $line -AuditPath $AuditPath
        $writer.WriteLine($response)
    }

    $script:ProgressHandler = $null
    $script:HostWriter = $null
    Disconnect-LambekMcp
}
