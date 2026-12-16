function Send-LambekMcpMessage {
    param(
        [hashtable] $Connection,
        [System.Collections.IDictionary] $Message
    )

    if ($Connection.Process.HasExited) {
        throw "The MCP server '$($Connection.Name)' has stopped."
    }
    $Connection.Process.StandardInput.WriteLine(($Message | ConvertTo-Json -Depth 30 -Compress))
    $Connection.Process.StandardInput.Flush()
}
