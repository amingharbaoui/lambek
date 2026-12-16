function Receive-LambekMcpLine {
    param(
        [hashtable] $Connection,
        [int] $TimeoutMs
    )

    # A pending read is kept when it times out, so no line is lost
    if ($null -eq $Connection.Reader) {
        $Connection.Reader = $Connection.Process.StandardOutput.ReadLineAsync()
    }
    if (-not $Connection.Reader.Wait([math]::Max(0, $TimeoutMs))) {
        return $null
    }

    $line = $Connection.Reader.Result
    $Connection.Reader = $null
    if ($null -eq $line) {
        throw "The MCP server '$($Connection.Name)' closed its output."
    }
    return $line
}
