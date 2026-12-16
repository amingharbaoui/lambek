function Get-LambekMcpToolHash {
    param([System.Collections.IDictionary] $Tool)

    # Name, input schema, and annotations: what the plan depends on
    $parts = [ordered]@{ name = $Tool.name; inputSchema = $null; annotations = $null }
    if ($Tool.Contains('inputSchema')) { $parts.inputSchema = $Tool.inputSchema }
    if ($Tool.Contains('annotations')) { $parts.annotations = $Tool.annotations }
    return Get-LambekHash -Text ($parts | ConvertTo-Json -Depth 30 -Compress)
}
