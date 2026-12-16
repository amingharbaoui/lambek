function Save-LambekSetting {
    # Written beside the others, the file kept whole
    param([string] $Name, [object] $Value)
    $settings = @{}
    if (Test-Path -LiteralPath $script:SettingsPath -PathType Leaf) {
        try { $settings = Get-Content -LiteralPath $script:SettingsPath -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable } catch { $settings = @{} }
        if ($settings -isnot [hashtable]) { $settings = @{} }
    }
    $settings[$Name] = $Value
    New-Item -ItemType Directory -Path (Split-Path -Path $script:SettingsPath -Parent) -Force | Out-Null
    [IO.File]::WriteAllText($script:SettingsPath, (ConvertTo-Json -InputObject $settings -Depth 5), [Text.UTF8Encoding]::new($false))
}
