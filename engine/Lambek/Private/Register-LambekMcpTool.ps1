function Register-LambekMcpTool {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary] $Entry,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]] $Tools
    )

    # One pack per server, rebuilt from its tool list
    $converted = ConvertTo-LambekMcpPack -Server $Entry.Name -Tools $Tools
    $Entry.Tools = $Tools
    $Entry.Skipped = $converted.Skipped
    $Entry.Pack = $converted.Data.Name

    if ($converted.Data.Actions.Count -gt 0) {
        Register-LambekPack -Data $converted.Data -Source "mcp:$($Entry.Name)" | Out-Null
    }
    else {
        Clear-LambekMcpPack -Name $converted.Data.Name
    }
}
