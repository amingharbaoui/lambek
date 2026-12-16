function Get-LambekSetting {
    # A setting of the data folder (settings.json), else its default
    param([string] $Name, [object] $Default)
    if (-not (Test-Path -LiteralPath $script:SettingsPath -PathType Leaf)) { return $Default }
    try { $settings = Get-Content -LiteralPath $script:SettingsPath -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable }
    catch { return $Default }
    if ($settings -is [hashtable] -and $settings.ContainsKey($Name)) { return $settings[$Name] }
    return $Default
}
