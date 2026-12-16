function Save-LambekMcpCache {
    param([string] $Path)

    $cache = [ordered]@{}
    foreach ($entry in $script:Mcp.Servers.Values) {
        if ($entry.Status -notin 'Connected', 'Ready') { continue }
        $cache[$entry.Name] = [ordered]@{ Hash = $entry.Config.Hash; Era = $entry.Era; Version = $entry.Version; Tools = @($entry.Tools) }
    }

    $folder = Split-Path -Path $Path -Parent
    if ($folder -and -not (Test-Path -LiteralPath $folder)) {
        New-Item -Path $folder -ItemType Directory -Force | Out-Null
    }
    Set-Content -LiteralPath $Path -Value ($cache | ConvertTo-Json -Depth 60 -Compress) -Encoding utf8NoBOM
}
