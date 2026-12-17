function Get-LambekAccessNeed {
    # The folders of this machine a plan would read or change and that the user has not let Lambek work in yet: each
    # one once, the folder itself for a folder, the folder that holds it for a file or for what does not exist yet. A
    # step that names no folder works where Lambek runs. Plans for servers are left to the folders of their inventory.
    # LAMBEK_ACCESS=open lets Lambek work everywhere its user may (tests, benchmarks), and says so in no answer
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    if ($env:LAMBEK_ACCESS -eq 'open') { return @() }
    $granted = @(Get-LambekAccessFolder | ForEach-Object { $_.Path })
    $granted += @($granted | ForEach-Object { Get-LambekRealPath -Path $_ } | Where-Object { $_ })
    $own = Split-Path -Path $script:AccessPath -Parent
    $granted += @($own, (Get-LambekRealPath -Path $own)) | Where-Object { $_ }

    $needed = [System.Collections.Generic.List[string]]::new()
    foreach ($step in @($Plan.Steps | Where-Object { $_.Action -and $_.Output -eq 'command' })) {
        $action = (Get-LambekAction -Id $step.Action).Action
        $named = @($action.Parameters | Where-Object { @($_['Entities']) -contains 'path' })
        if ($named.Count -eq 0) { continue }
        $paths = @(@($step.Reads) + @($step.Writes) | Where-Object { $_ })
        # (no folder said: either it looks only in the folders given, through their index, or where Lambek runs)
        # (with no folder given yet, the first one asked for is the user's own folder)
        if ($paths.Count -eq 0 -and $step.Script -match 'Get-LambekIndexedFile') {
            if (@(Get-LambekAccessFolder).Count -gt 0) { continue }
            $paths = @([Environment]::GetFolderPath('UserProfile'))
        }
        if ($paths.Count -eq 0) { $paths = @((Get-Location).ProviderPath) }
        foreach ($path in $paths) {
            if (-not [IO.Path]::IsPathFullyQualified($path)) { $path = Join-Path (Get-Location).ProviderPath $path }
            $path = [IO.Path]::GetFullPath($path)
            $real = Get-LambekRealPath -Path $path
            $inside = @($path, $real) | Where-Object { $_ } | ForEach-Object {
                $one = $_
                @($granted | Where-Object { Test-LambekPathInside -Path $one -Folder $_ }).Count -gt 0
            }
            if (@($inside | Where-Object { -not $_ }).Count -eq 0) { continue }
            $folder = $(if (Test-Path -LiteralPath $path -PathType Container) { $path } else { Split-Path -Path $path -Parent })
            if (-not $folder) { $folder = $path }
            $folder = $folder.TrimEnd('\', '/')
            if (-not $folder) { $folder = [IO.Path]::GetPathRoot($path) }
            if (-not $needed.Contains($folder)) { $needed.Add($folder) }
        }
    }
    return @($needed)
}
