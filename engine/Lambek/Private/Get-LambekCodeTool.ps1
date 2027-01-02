function Get-LambekCodeTool {
    param([string[]] $Name)

    # The first of the names that is a program on this machine; what Windows puts in WindowsApps comes last, for it may
    # only be a shortcut to its store
    $found = @(foreach ($candidate in $Name) { Get-Command -Name $candidate -CommandType Application -ErrorAction SilentlyContinue | ForEach-Object { $_.Source } })
    return @($found | Where-Object { $_ } | Sort-Object -Stable { $_ -match '[\\/]WindowsApps[\\/]' }) | Select-Object -First 1
}
