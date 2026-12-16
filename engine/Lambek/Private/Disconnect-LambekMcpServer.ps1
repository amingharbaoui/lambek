function Disconnect-LambekMcpServer {
    param([hashtable] $Connection)

    # Close stdin, wait, then stop the process
    $process = $Connection.Process
    if ($null -eq $process -or $process.HasExited) { return }
    try { $process.StandardInput.Close() } catch { Write-Verbose $_.Exception.Message }
    if (-not $process.WaitForExit(2000)) {
        try { $process.Kill($true) } catch { Write-Verbose $_.Exception.Message }
    }
}
