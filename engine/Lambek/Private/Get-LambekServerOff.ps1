function Get-LambekServerOff {
    # The Windows servers that are off, by name, with why: their port does not open in a moment. All are tried at
    # once. A session to such a server would wait much longer to say the same, and the others with it. (Linux servers
    # are not tried here: ssh runs beside Lambek, and says it itself)
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Servers,

        [int] $KnockSeconds = 3
    )

    $off = @{}
    $knocks = @(foreach ($server in $Servers | Where-Object Transport -EQ 'WinRM') {
            $client = [Net.Sockets.TcpClient]::new()
            [pscustomobject]@{ Server = $server; Client = $client; Task = $client.ConnectAsync([string] $server.Address, [int] $server.Port) }
        })
    if ($knocks.Count -eq 0) { return $off }

    try { [void] [Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]] @($knocks.Task), $KnockSeconds * 1000) }
    catch { Write-Verbose "A server refused: $($_.Exception.Message)" }
    foreach ($knock in $knocks) {
        $open = $knock.Task.IsCompletedSuccessfully
        $knock.Client.Dispose()
        if (-not $open) { $off[$knock.Server.Name] = "$($knock.Server.Name) does not answer at $($knock.Server.Address):$($knock.Server.Port)." }
    }
    return $off
}
